#!/bin/sh

. ./ci-vars.sh

get_env_abort()
{
  echo "ERROR: ${1}" >&2
  exit 1
}

if [ -z "${PYTHON_VERSION:-}" ]; then
    # no version is selected: build with the python3 installed on the machine
    SYSTEM_PYTHON=python3
    command -v "${SYSTEM_PYTHON}" >/dev/null 2>&1 \
        || get_env_abort "python3 not found. Install Python or set PYTHON_VERSION in ci-vars.sh."
elif [ "$(uname)" = "Darwin" ]; then
    # there is no deadsnakes PPA on macOS: the selected version must be installed already
    SYSTEM_PYTHON=$(command -v "python${PYTHON_VERSION}") \
        || get_env_abort "python${PYTHON_VERSION} not found. Install it (e.g. brew install python@${PYTHON_VERSION}) or clear PYTHON_VERSION in ci-vars.sh."
else
    SYSTEM_PYTHON="/usr/bin/python${PYTHON_VERSION}"
    PYTHON_PACKAGES="python${PYTHON_VERSION} python${PYTHON_VERSION}-venv python${PYTHON_VERSION}-dev"
    if [ ! -x "${SYSTEM_PYTHON}" ] || ! dpkg-query -W ${PYTHON_PACKAGES} >/dev/null 2>&1; then
        SUDO=
        [ "$(id -u)" -eq 0 ] || SUDO=sudo
        echo "Installing Python ${PYTHON_VERSION} from the deadsnakes PPA ..."
        ${SUDO} apt-get update
        ${SUDO} apt-get install -y software-properties-common
        ${SUDO} add-apt-repository -y ppa:deadsnakes/ppa
        ${SUDO} apt-get update
        ${SUDO} apt-get install -y ${PYTHON_PACKAGES}
    fi
    [ -x "${SYSTEM_PYTHON}" ] \
        || get_env_abort "${SYSTEM_PYTHON} not found. Python ${PYTHON_VERSION} could not be installed."
fi
echo "Building with $(${SYSTEM_PYTHON} --version) ($(command -v ${SYSTEM_PYTHON}))"

# create and/or activate the virtual environment for the build
VENV_DIR="./env_for_openfhe_wheel"
# created once all the packages are installed: without it the environment is incomplete
VENV_READY="${VENV_DIR}/.packages-installed"
if [ -d ${VENV_DIR} ]; then
    if [ "$(${VENV_DIR}/bin/python -c 'import sys; print(".".join(map(str, sys.version_info[:2])))' 2>/dev/null)" != \
         "$(${SYSTEM_PYTHON} -c 'import sys; print(".".join(map(str, sys.version_info[:2])))')" ]; then
        echo "Recreating ${VENV_DIR}: it does not use ${SYSTEM_PYTHON}"
        rm -rf ${VENV_DIR}
    elif [ ! -f "${VENV_READY}" ]; then
        echo "Recreating ${VENV_DIR}: its packages were not installed completely"
        rm -rf ${VENV_DIR}
    fi
fi

if [ ! -d ${VENV_DIR} ]; then
    if ! ${SYSTEM_PYTHON} -m venv ${VENV_DIR}; then
        rm -rf ${VENV_DIR}
        get_env_abort "${SYSTEM_PYTHON} is unable to create a virtual environment. Is its venv module installed?"
    fi
    . ${VENV_DIR}/bin/activate

    # tools that bundle the external libraries (e.g. the OpenMP runtime) into the wheel
    if [ "$(uname)" = "Darwin" ]; then
        BUNDLING_TOOLS="delocate"
    else
        BUNDLING_TOOLS="patchelf auditwheel"
    fi
    # install all necessary packages
    # pip install pybind11-stubgen
    python3 -m pip install "pybind11[global]" \
        && python3 -m pip install --upgrade pip setuptools wheel build \
        && python3 -m pip install twine \
        && python3 -m pip install ${BUNDLING_TOOLS} \
        || get_env_abort "unable to install the build packages into ${VENV_DIR}"
    touch "${VENV_READY}"
else
    # source ${VENV_DIR}/bin/activate
    . ${VENV_DIR}/bin/activate
fi

PYTHON_EXE="${VIRTUAL_ENV}/bin/python"
export PYTHON_EXE
