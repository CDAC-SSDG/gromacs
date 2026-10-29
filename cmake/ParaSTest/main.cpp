#
#This file is part of the GROMACS molecular simulation package.
#
#Copyright 2021 - The            GROMACS Authors
#and the project initiators Erik Lindahl, Berk Hess and David van der Spoel.
#Consult the AUTHORS / COPYING files and https: // www.gromacs.org for details.
#
#GROMACS is free software; you can                   redistribute it and / or
#modify it under the terms of the GNU Lesser General Public License
#as published by the Free Software Foundation; either version 2.1
#of the License, or (at your option) any later version.
#
#GROMACS is distributed in the hope that it will be useful,
#but WITHOUT ANY WARRANTY; without even the implied warranty of
#MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.See the GNU
#Lesser General Public License for more                  details.
#
#You should have received a copy of the GNU Lesser General Public
#License along with                                GROMACS; if not, see
#https: // www.gnu.org/licenses, or write to the Free Software Foundation,
#Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110 - 1301 USA.
#
#If you want to redistribute modifications to GROMACS, please
#consider that scientific software is very    special.Version
#control is crucial - bugs must be traceable.We will be happy to
#consider code for inclusion in the official            distribution, but
#derived work must not be called official GROMACS.Details are found
#in the README& COPYING files - if they are missing, get the
#official version at                        https: // www.gromacs.org.
#
#To help us fund GROMACS development, we humbly ask that you cite
#the research papers on the package.Check out https: // www.gromacs.org.

#include <iomanip>
#include <iostream>
#include <vector>

#include <sycl/sycl.hpp>

using namespace sycl;
using namespace std;

int main()
{
    size_t N = 100;

    queue q;

    int* vectorA = malloc_shared<int>(N, q);
    int* vectorB = malloc_shared<int>(N, q);
    int* result  = malloc_shared<int>(N, q);

    for (size_t i = 0; i < N; ++i)
    {
        vectorA[i] = i + 1;
        vectorB[i] = (i + 1) * 2;
    }

    q.submit(
            [&](handler& cgh)
            {
                cgh.parallel_for<class vector_addition>(range<1>(N),
                                                        [=](sycl::id<1> id)
                                                        {
                                                            size_t i  = id[0];
                                                            result[i] = vectorA[i] + vectorB[i];
                                                        });
            });

    q.wait();

    free(vectorA, q);
    free(vectorB, q);
    free(result, q);

    return 0;
}