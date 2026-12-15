OS_NAME=Ubuntu
OS_RELEASE=24.04
# CPython version the wheel is built with. Empty by default: the wheel is built with the python3
# installed on the machine, and the build fails if there is none.
# Set it to build with a specific version, which is installed from the deadsnakes PPA on Ubuntu
# if it is missing. Example:
# PYTHON_VERSION=3.13
PYTHON_VERSION=
# C++ compiler the wheel is built with: g++ or clang++, optionally with a version (g++-14, clang++-18).
# The matching C compiler (gcc or clang) and OpenMP runtime (libgomp or libomp) are used with it.
# Leave empty to use the default compiler on the machine.
# Examples:
# CXX_COMPILER=g++          (the default g++; the C compiler is gcc)
# CXX_COMPILER=g++-14       (the C compiler is gcc-14)
# CXX_COMPILER=clang++      (the default clang++; the C compiler is clang)
# CXX_COMPILER=clang++-18   (the C compiler is clang-18)
# ATTN: because of readthedocs.com CXX_COMPILER should not be set to a default value
CXX_COMPILER=
OPENFHE_TAG=v1.6.2
OPENFHE_PYTHON_TAG=v1.6.2.0
# subsequent release number for the given OPENFHE_TAG.
WHEEL_MINOR_VERSION=0
# Example of a wheel version based on the vars values in this file:
# OS_RELEASE=24.04
# OPENFHE_TAG=v1.2.3
# WHEEL_MINOR_VERSION=9
# then the wheel version will be: 1.2.3.9.24.04

# DO NOT set WHEEL_TEST_VERSION unless you are building a test/dev wheel.
# if WHEEL_TEST_VERSION=5 then the wheel version will be: 1.2.3.9.24.04.dev5
WHEEL_TEST_VERSION=

# Additional arguments to cmake.
# Be careful with this option as it is supposed to be used to pass cmake flags for manual workflow only. Example:
# ADDL_CMAKE_FLAGS="-DCMAKE_BUILD_TYPE=Release"
# To select the compiler use CXX_COMPILER above.
ADDL_CMAKE_FLAGS=

# PARALELLISM is used to expedite the build process in ./scripts/common-functions.sh
if [ "${READTHEDOCS:-}" = "True" ]; then
    PARALELLISM=2
else
    PARALELLISM=11
fi
