#!/bin/sh

. ./ci-vars.sh
. ./scripts/common-functions.sh

export PIP_USE_PEP517=1

if [ -z "${PYTHON_EXE:-}" ]; then
    PYTHON_EXE=python3
    [ -z "${PYTHON_VERSION:-}" ] || PYTHON_EXE="/usr/bin/python${PYTHON_VERSION}"
fi
command -v "${PYTHON_EXE}" >/dev/null 2>&1 || abort "${PYTHON_EXE} not found"

OS_TYPE="$(uname)"

# WHEEL [OUTPUT] VERSION
WHEEL_VERSION=$(get_wheel_version ${OS_RELEASE} ${OPENFHE_TAG} ${WHEEL_MINOR_VERSION} ${WHEEL_TEST_VERSION})
if [ -z "$WHEEL_VERSION" ]; then
  abort "${0}: WHEEL_VERSION has not been specified."
fi

# =============================================================================
#
ROOT=$(pwd)
BUILD_DIR=${ROOT}/build
echo "${0}: BUILD_DIR - ${BUILD_DIR}"

separator
echo "OPENFHE_PYTHON WHEEL BUILD PARAMETERS"
echo
echo "WHEEL_VERSION      : " ${WHEEL_VERSION}
separator

# ASSEMBLE WHEEL ROOT FILESYSTEM
cd ${BUILD_DIR} || abort "unable to cd into ${BUILD_DIR}"
WHEEL_ROOT="${BUILD_DIR}/wheel-root"
rm -rf ${WHEEL_ROOT}

mkdir -p ${WHEEL_ROOT}
mkdir -p ${WHEEL_ROOT}/openfhe
mkdir -p ${WHEEL_ROOT}/openfhe/lib

echo "OPENFHE_PYTHON module"
INSTALL_PATH=$(get_install_path ${BUILD_DIR})
echo "OPENFHE module"
# add the python module to the wheel
cp ${INSTALL_PATH}/*.so ${WHEEL_ROOT}/openfhe || abort "the python module is missing in ${INSTALL_PATH}"
# add __init__.py to the wheel
cp ${INSTALL_PATH}/__init__.py ${WHEEL_ROOT}/openfhe || abort "__init__.py is missing in ${INSTALL_PATH}"
# files necessary for find_package()
# cp -r ${INSTALL_PATH}/lib/OpenFHE/ ${WHEEL_ROOT}/openfhe/lib
if [ "$OS_TYPE" = "Linux" ]; then
    # add libOPENFHE*.so to the wheel
    cp ${INSTALL_PATH}/lib/*.so.1 ${WHEEL_ROOT}/openfhe/lib \
        || abort "the OpenFHE libraries are missing in ${INSTALL_PATH}/lib"
elif [ "$OS_TYPE" = "Darwin" ]; then
    # add libOPENFHE*.dylib to the wheel
    cp ${INSTALL_PATH}/lib/*.1.dylib ${WHEEL_ROOT}/openfhe/lib \
        || abort "the OpenFHE libraries are missing in ${INSTALL_PATH}/lib"
fi
# add ci-vars.sh as build-config.txt to the wheel for reference
cp ${ROOT}/ci-vars.sh ${WHEEL_ROOT}/openfhe/build-config.txt
chmod 644 ${WHEEL_ROOT}/openfhe/build-config.txt

############################################################################
### Adding all necessary libraries
############################################################################
# The OpenMP runtime is not copied here: the repair step below (auditwheel on Linux,
# delocate on macOS) adds the one the OpenFHE libraries are linked against and patches
# them to load that copy.

cd ${ROOT}
# The wheel is built and verified in a staging directory and moved to the output directory
# only at the end, so a failed build leaves the output directory as it was.
DIST_DIR="${BUILD_DIR}/dist"
DIST_NEW_DIR="${BUILD_DIR}/dist_new"
rm -rf "${DIST_NEW_DIR}"

# --no-deps: build only the openfhe wheel. Without it pip also downloads a wheel for
# every declared dependency into the output directory, which consumers that expect a
# single wheel there (the openfhe-python docs builder) reject. The dependencies stay
# recorded in the wheel's metadata and are resolved at install time.
#
# Build an intermediate wheel and let the repair tool produce the final one: it bundles
# the external libraries the binaries need and sets the platform tag.
DIST_TEMP_DIR="${BUILD_DIR}/dist_temp"
rm -rf "${DIST_TEMP_DIR}"
"${PYTHON_EXE}" -m pip wheel . --use-pep517 --no-deps -w "${DIST_TEMP_DIR}" || abort "wheel build failed"
if [ "$OS_TYPE" = "Linux" ]; then
    "${PYTHON_EXE}" -m auditwheel repair "${DIST_TEMP_DIR}"/openfhe-*.whl -w "${DIST_NEW_DIR}" \
        || abort "auditwheel repair failed"
elif [ "$OS_TYPE" = "Darwin" ]; then
    "${PYTHON_EXE}" -m delocate.cmd.delocate_wheel -v "${DIST_TEMP_DIR}"/openfhe-*.whl -w "${DIST_NEW_DIR}" \
        || abort "delocate-wheel failed"
else
    abort "unsupported operating system: ${OS_TYPE}"
fi

set -- "${DIST_NEW_DIR}"/openfhe-*.whl
if [ "$#" -ne 1 ] || [ ! -f "$1" ]; then
    abort "expected exactly one openfhe wheel in ${DIST_NEW_DIR}"
fi
NEW_WHEEL="$1"
case "$(basename "${NEW_WHEEL}")" in
    *-none-any.whl)
        abort "native OpenFHE wheel was incorrectly tagged as platform-independent"
        ;;
esac

separator
# Install the wheel into a clean virtual environment and import it. This catches
# packaging bugs that the build itself cannot: missing runtime dependencies in the
# wheel metadata (the module imports its dependencies, e.g. numpy, at load time),
# missing bundled libraries, and broken module layout.
echo "Verifying the wheel in a clean virtual environment ..."
VENV_DIR="${BUILD_DIR}/wheel-verify-venv"
rm -rf "${VENV_DIR}"
"${PYTHON_EXE}" -m venv "${VENV_DIR}"
"${VENV_DIR}/bin/pip" install --quiet "${NEW_WHEEL}" || abort "wheel install failed"
"${VENV_DIR}/bin/python" -c "import openfhe; print('wheel verification OK: openfhe', openfhe.__version__)" \
    || abort "importing openfhe from the installed wheel failed"

separator
publish_wheels "${DIST_NEW_DIR}" "${DIST_DIR}"
rmdir "${DIST_NEW_DIR}"

echo
echo "Done."
