#!/bin/sh

. ./ci-vars.sh
. ./scripts/common-functions.sh

ROOT=$(pwd)
BUILD_DIR=${ROOT}/build
echo "${0}: BUILD_DIR - ${BUILD_DIR}"
CMAKE_DEFAULT_ARGS=$(get_cmake_default_args ${BUILD_DIR})

# Both OpenFHE and openfhe-python are built with the compiler selected in ci-vars.sh.
CXX_COMPILER_PATH=
if [ -n "${CXX_COMPILER:-}" ]; then
    C_COMPILER=$(get_c_compiler "${CXX_COMPILER}") \
        || abort "CXX_COMPILER must be g++ or clang++ (optionally with a version), not '${CXX_COMPILER}'"
    CXX_COMPILER_PATH=$(command -v "${CXX_COMPILER}") || abort "${CXX_COMPILER} not found"
    C_COMPILER_PATH=$(command -v "${C_COMPILER}") || abort "${C_COMPILER} not found"
    CMAKE_DEFAULT_ARGS=${CMAKE_DEFAULT_ARGS}" -DCMAKE_CXX_COMPILER=${CXX_COMPILER_PATH} -DCMAKE_C_COMPILER=${C_COMPILER_PATH}"
fi
# ADDL_CMAKE_FLAGS go last, so they take precedence
CMAKE_DEFAULT_ARGS=${CMAKE_DEFAULT_ARGS}" ${ADDL_CMAKE_FLAGS}"

# ATTN: get_configured_compiler MUST NOT print anything else, but the compiler !!!
# Returns the compiler (CXX or C) the given repo is configured with; nothing if it is not configured yet.
get_configured_compiler()
{
  CACHE_FILE="${1}/build/CMakeCache.txt"
  [ -f "${CACHE_FILE}" ] || return 0
  sed -n "s/^CMAKE_${2}_COMPILER:[A-Z]*=//p" "${CACHE_FILE}"
}

# cmake is run only once per build directory, so a directory configured earlier keeps
# its compiler. Abort instead of silently building OpenFHE with a different one.
check_configured_compiler()
{
  CONFIGURED_COMPILER=$(get_configured_compiler ${1} CXX)
  [ -n "${CXX_COMPILER_PATH}" ] && [ -n "${CONFIGURED_COMPILER}" ] || return 0
  if [ "${CONFIGURED_COMPILER}" != "${CXX_COMPILER_PATH}" ]; then
      abort "${1} is configured with ${CONFIGURED_COMPILER}; remove ${BUILD_DIR} to build with ${CXX_COMPILER_PATH}"
  fi
}

if [ "$(uname)" = "Darwin" ]; then
    CMAKE_DEFAULT_ARGS=${CMAKE_DEFAULT_ARGS}" -DCMAKE_CROSSCOMPILING=1 -DRUN_HAVE_STD_REGEX=0 -DRUN_HAVE_POSIX_REGEX=0"
fi

echo "CMAKE_DEFAULT_ARGS: ${CMAKE_DEFAULT_ARGS}"

### build openfhe-development
OPENFHE_REPO="https://github.com/openfheorg/openfhe-development.git"
OPENFHE_DIR="${BUILD_DIR}/openfhe-development"
OPENFHE_CMAKE_ARGS=${CMAKE_DEFAULT_ARGS}
OPENFHE_CMAKE_ARGS=${OPENFHE_CMAKE_ARGS}" -DBUILD_STATIC=OFF -DBUILD_SHARED=ON"
OPENFHE_CMAKE_ARGS=${OPENFHE_CMAKE_ARGS}" -DBUILD_BENCHMARKS=OFF -DBUILD_UNITTESTS=OFF -DBUILD_EXAMPLES=OFF"
# OPENFHE_CMAKE_ARGS=${OPENFHE_CMAKE_ARGS}" -DWITH_OPENMP=OFF"

clone ${OPENFHE_REPO} ${OPENFHE_DIR}
check_configured_compiler ${OPENFHE_DIR}
build_install_tag_with_args ${OPENFHE_DIR} ${OPENFHE_TAG} "${OPENFHE_CMAKE_ARGS}" ${PARALELLISM}

### build openfhe-python
OPENFHE_PYTHON_REPO="https://github.com/openfheorg/openfhe-python.git"
OPENFHE_PYTHON_DIR="${BUILD_DIR}/openfhe-python"
if [ -z "${PYTHON_EXE:-}" ]; then
    PYTHON_EXE=python3
    [ -z "${PYTHON_VERSION:-}" ] || PYTHON_EXE="/usr/bin/python${PYTHON_VERSION}"
fi
PYTHON_PATH=$(command -v "${PYTHON_EXE}") || abort "${PYTHON_EXE} not found"
# openfhe-python is always built with the compiler OpenFHE was built with, also when no
# compiler is selected in ci-vars.sh: a different one may link another OpenMP runtime.
OPENFHE_CXX_COMPILER=$(get_configured_compiler ${OPENFHE_DIR} CXX)
OPENFHE_C_COMPILER=$(get_configured_compiler ${OPENFHE_DIR} C)
[ -n "${OPENFHE_CXX_COMPILER}" ] && [ -n "${OPENFHE_C_COMPILER}" ] \
    || abort "unable to find the compiler ${OPENFHE_DIR} is configured with"
OPENFHE_PYTHON_CMAKE_ARGS="${CMAKE_DEFAULT_ARGS} -DCMAKE_CXX_COMPILER=${OPENFHE_CXX_COMPILER} -DCMAKE_C_COMPILER=${OPENFHE_C_COMPILER}"
OPENFHE_PYTHON_CMAKE_ARGS="${OPENFHE_PYTHON_CMAKE_ARGS} -DPYTHON_EXECUTABLE_PATH=${PYTHON_PATH}"

# cmake is run only once per build directory, so openfhe-python stays configured for the
# Python and the compiler it was first built with. When either changes, remove its build
# directory to have it configured again, and remove the modules installed for any other
# Python: all of them would be added to the wheel. OpenFHE itself does not depend on
# Python and is not rebuilt.
check_openfhe_python_configuration()
{
  # the module's file name suffix identifies the Python: .cpython-313-x86_64-linux-gnu.so
  MODULE_SUFFIX=$("${PYTHON_PATH}" -c 'import sysconfig; print(sysconfig.get_config_var("EXT_SUFFIX"))') \
      || abort "unable to get the module suffix from ${PYTHON_PATH}"
  STAMP_FILE="${BUILD_DIR}/openfhe-python.python"
  CONFIGURED_COMPILER=$(get_configured_compiler ${1} CXX)
  if [ -d "${1}/build" ] && [ "$(cat "${STAMP_FILE}" 2>/dev/null)" != "${MODULE_SUFFIX}" ]; then
      echo "Removing ${1}/build: it is not configured for ${PYTHON_PATH}"
      rm -rf "${1}/build" || abort "unable to remove ${1}/build"
  elif [ -n "${CONFIGURED_COMPILER}" ] && [ "${CONFIGURED_COMPILER}" != "${OPENFHE_CXX_COMPILER}" ]; then
      echo "Removing ${1}/build: it is configured with ${CONFIGURED_COMPILER}, but OpenFHE with ${OPENFHE_CXX_COMPILER}"
      rm -rf "${1}/build" || abort "unable to remove ${1}/build"
  fi
  INSTALL_PATH=$(get_install_path ${BUILD_DIR})
  for MODULE in "${INSTALL_PATH}"/openfhe.*.so; do
      [ -e "${MODULE}" ] && [ "${MODULE}" != "${INSTALL_PATH}/openfhe${MODULE_SUFFIX}" ] || continue
      echo "Removing ${MODULE}: it was built for a different Python"
      rm -f "${MODULE}" || abort "unable to remove ${MODULE}"
  done
  echo "${MODULE_SUFFIX}" > "${STAMP_FILE}" || abort "unable to write ${STAMP_FILE}"
}

clone ${OPENFHE_PYTHON_REPO} ${OPENFHE_PYTHON_DIR}
check_openfhe_python_configuration ${OPENFHE_PYTHON_DIR}
build_install_tag_with_args ${OPENFHE_PYTHON_DIR} ${OPENFHE_PYTHON_TAG} "${OPENFHE_PYTHON_CMAKE_ARGS}" ${PARALELLISM}

separator

