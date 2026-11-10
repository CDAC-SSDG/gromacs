# 
# This file is part of the GROMACS molecular simulation package. 
# 
# Copyright 2020- The GROMACS Authors 
# and the project initiators Erik Lindahl, Berk Hess and David van der Spoel. 
# Consult the AUTHORS/COPYING files and https://www.gromacs.org for details. 
# 
# GROMACS is free software; you can redistribute it and/or 
# modify it under the terms of the GNU Lesser General Public License 
# as published by the Free Software Foundation; either version 2.1 
# of the License, or (at your option) any later version. 
# 
# GROMACS is distributed in the hope that it will be useful, 
# but WITHOUT ANY WARRANTY; without even the implied warranty of 
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU 
# Lesser General Public License for more details. 
# 
# You should have received a copy of the GNU Lesser General Public 
# License along with GROMACS; if not, see 
# https://www.gnu.org/licenses, or write to the Free Software Foundation, 
# Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301  USA. 
# 
# If you want to redistribute modifications to GROMACS, please 
# consider that scientific software is very special. Version 
# control is crucial - bugs must be traceable. We will be happy to 
# consider code for inclusion in the official distribution, but 
# derived work must not be called official GROMACS. Details are found 
# in the README & COPYING files - if they are missing, get the 
# official version at https://www.gromacs.org. 
# 
# To help us fund GROMACS development, we humbly ask that you cite 
# the research papers on the package. Check out https://www.gromacs.org. 

include(CheckCXXCompilerFlag)

if(NOT GMX_GPU_SYCL OR NOT GMX_SYCL_PARAS)
    message(FATAL_ERROR "Internal error: ParaS configuration included without GMX_SYCL=PARAS")
endif()

if(NOT CMAKE_CXX_COMPILER_ID MATCHES "^(Clang|IntelLLVM)$")
    message(FATAL_ERROR "ParaS requires a Clang-based C++ compiler; found ${CMAKE_CXX_COMPILER_ID}")
endif()

# The caller selects parascc with -DCMAKE_CXX_COMPILER=parascc.
set(PARAS_CLANG "${CMAKE_CXX_COMPILER}")

if(NOT PARAS_TARGETS)
    message(FATAL_ERROR "Set PARAS_TARGETS (for example, -DPARAS_TARGETS=cuda:sm_70 or -DPARAS_TARGETS=gfx:gfx90a)")
endif()

set(GMX_PARAS_HAVE_CUDA_TARGET OFF)
set(GMX_PARAS_HAVE_HIP_TARGET OFF)
set(GMX_PARAS_HAVE_HIP_WAVE32_TARGET OFF)
set(GMX_PARAS_HAVE_HIP_WAVE64_TARGET OFF)

if(PARAS_TARGETS MATCHES "^cuda:")
    set(GMX_PARAS_HAVE_CUDA_TARGET ON)
elseif(PARAS_TARGETS MATCHES "^gfx:")
    set(GMX_PARAS_HAVE_HIP_TARGET ON)
else()
    message(FATAL_ERROR "Unsupported PARAS_TARGETS='${PARAS_TARGETS}' (expected cuda:... or gfx:...)")
endif()

message(STATUS "ParaS compiler: ${CMAKE_CXX_COMPILER}")
message(STATUS "ParaS target: ${PARAS_TARGETS}")

# ParaS compilation options used for GROMACS SYCL sources.
# PARAS_EXTRA_COMPILE_OPTIONS may be supplied by the user.
set(PARAS_EXTRA_COMPILE_OPTIONS "${PARAS_EXTRA_COMPILE_OPTIONS}")
list(APPEND PARAS_EXTRA_COMPILE_OPTIONS -ffast-math)
list(REMOVE_DUPLICATES PARAS_EXTRA_COMPILE_OPTIONS)

# Discover only the runtime dependencies required by the selected backend.
if(GMX_PARAS_HAVE_CUDA_TARGET)
    find_package(CUDAToolkit REQUIRED)
endif()

# Used by GROMACS to compile its SYCL translation units.
function(add_sycl_to_target)
    cmake_parse_arguments(ADD_SYCL "" "TARGET" "SOURCES" ${ARGN})
    if(NOT ADD_SYCL_TARGET OR NOT TARGET "${ADD_SYCL_TARGET}")
        message(FATAL_ERROR "add_sycl_to_target requires an existing TARGET")
    endif()
    if(NOT ADD_SYCL_SOURCES)
        message(FATAL_ERROR "add_sycl_to_target requires SOURCES")
    endif()

    set_property(SOURCE ${ADD_SYCL_SOURCES} APPEND PROPERTY COMPILE_OPTIONS
        -parasdevice "${PARAS_TARGETS}" ${PARAS_EXTRA_COMPILE_OPTIONS})

    if(GMX_PARAS_HAVE_CUDA_TARGET)
        target_link_libraries(${ADD_SYCL_TARGET} PUBLIC CUDA::cudart)
    endif()
endfunction()

# Validate the actual ParaS compilation path, not just the compiler ID.
# cmake/ParaSTest/CMakeLists.txt must consume PARAS_TARGETS and invoke
# parascc with -parasdevice, compiling and linking a small SYCL kernel.
set(_PARAS_TEST_CONFIGURATION
    "${CMAKE_CXX_COMPILER}|${CMAKE_CXX_FLAGS}|${CMAKE_EXE_LINKER_FLAGS}|${PARAS_TARGETS}|${PARAS_EXTRA_COMPILE_OPTIONS}|${CUDAToolkit_ROOT}")
string(SHA256 _PARAS_TEST_HASH "${_PARAS_TEST_CONFIGURATION}")
if(NOT "${GMX_PARAS_TEST_HASH}" STREQUAL "${_PARAS_TEST_HASH}")
    unset(GMX_PARAS_COMPILATION_WORKS CACHE)
    set(GMX_PARAS_TEST_HASH "${_PARAS_TEST_HASH}" CACHE INTERNAL "ParaS compiler test configuration")
endif()

if(NOT DEFINED GMX_PARAS_COMPILATION_WORKS)
        message(STATUS "Checking for valid ParaS compiler")
    try_compile(GMX_PARAS_COMPILATION_WORKS
        PROJECT ParaSTest
        SOURCE_DIR "${CMAKE_SOURCE_DIR}/cmake/ParaSTest"
        BINARY_DIR "${CMAKE_BINARY_DIR}/CMakeTmpParaSTest"
        CMAKE_FLAGS
            "-DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}"
            "-DCMAKE_CXX_FLAGS=${CMAKE_CXX_FLAGS}"
            "-DCMAKE_EXE_LINKER_FLAGS=${CMAKE_EXE_LINKER_FLAGS}"
            "-DCMAKE_BUILD_TYPE=${CMAKE_BUILD_TYPE}"
            "-DPARAS_TARGETS=${PARAS_TARGETS}"
            "-DCUDAToolkit_ROOT=${CUDAToolkit_ROOT}"
        OUTPUT_VARIABLE _PARAS_COMPILATION_OUTPUT)
    if(NOT GMX_PARAS_COMPILATION_WORKS)
        message(FATAL_ERROR "ParaS compilation test failed:\n${_PARAS_COMPILATION_OUTPUT}")
    endif()
    message(STATUS "Checking for valid ParaS compiler - success")
endif()

# FFT and GPU architecture policy remain GROMACS concerns.
if(GMX_GPU_FFT_VKFFT)
    include(gmxManageVkFft)
    set(_sycl_has_valid_fft TRUE)
endif()

if(GMX_PARAS_HAVE_HIP_TARGET AND GMX_GPU_FFT_ROCFFT)
    find_package(rocfft CONFIG REQUIRED)
    set(_sycl_has_valid_fft TRUE)
endif()

# Report compiler flags

set(PARAS_COMPILER_INFO "${CMAKE_CXX_COMPILER}")

set(PARAS_COMPILER_FLAGS "${CMAKE_CXX_FLAGS}")

string(REPLACE ";" " " PARAS_EXTRA_COMPILE_OPTIONS_STR
       "${PARAS_EXTRA_COMPILE_OPTIONS}")
string(STRIP "${PARAS_EXTRA_COMPILE_OPTIONS_STR}"
       PARAS_EXTRA_COMPILE_OPTIONS_STR)

set(PARAS_DEVICE_COMPILER_FLAGS
    "-parasdevice ${PARAS_TARGETS} ${PARAS_EXTRA_COMPILE_OPTIONS_STR}")
string(STRIP "${PARAS_DEVICE_COMPILER_FLAGS}"
       PARAS_DEVICE_COMPILER_FLAGS)

mark_as_advanced(CLEAR PARAS_TARGETS)
