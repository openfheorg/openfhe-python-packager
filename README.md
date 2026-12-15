# This repository contains scripts to build a python wheel for openfhe-python (Python wrapper for OpenFHE C++ library).


## How to build a new wheel

### Python version

`PYTHON_VERSION` in [ci-vars.sh](https://github.com/openfheorg/openfhe-python-packager/blob/main/ci-vars.sh) is the single setting that controls the wheel's Python version. It is empty by default:

- Empty (or removed): the wheel is built with the `python3` installed on the machine, so the wheel's Python version is the version of that interpreter. The build stops with an error if `python3` is not found; nothing is installed in this case. The interpreter must have venv support and development headers available (`python3-venv` and `python3-dev` on Ubuntu). Docker builds use Ubuntu's default Python.
- Set to a `<major>.<minor>` version (e.g. `PYTHON_VERSION=3.13`): the wheel is built with that interpreter. Ubuntu local and Docker builds install the matching interpreter, venv module, and development headers from the [deadsnakes PPA](https://launchpad.net/~deadsnakes/+archive/ubuntu/ppa) if they are missing. A local build requires root or `sudo` access for that; a Docker build installs them only inside the image.

The build environment is recreated automatically when its Python major/minor version does not match the selected interpreter. openfhe-python is then configured and built again for the new interpreter; OpenFHE itself is not rebuilt, so `./build` does not have to be removed to switch the Python version.

### Compiler

`CXX_COMPILER` in [ci-vars.sh](https://github.com/openfheorg/openfhe-python-packager/blob/main/ci-vars.sh) selects the compiler for both OpenFHE and openfhe-python:

- Set it to `g++` or `clang++`, optionally with a version (`g++-14`, `clang++-18`). The matching C compiler (`gcc` or `clang`) is used with it.
- Leave it empty to use the machine's default compiler.

The wheel bundles the OpenMP runtime the libraries were linked against: `libgomp` for g++ and `libomp` for clang++. Docker builds install the selected compiler; for a local build it must already be installed, and clang++ also needs the LLVM OpenMP package (`libomp-dev`, or `libomp-<version>-dev` for a versioned clang++).

The compiler is fixed when a build directory is first configured, so remove `./build` before building with a different one. openfhe-python is always built with the compiler OpenFHE was built with, also when `CXX_COMPILER` is empty.

### Docker build

1. Edit [ci-vars.sh](https://github.com/openfheorg/openfhe-python-packager/blob/main/ci-vars.sh) to update repo tags or build settings as needed. These changes will be picked up automatically by the build script.
2. Run [build_openfhe_wheel_docker_ubu_24.sh](https://github.com/openfheorg/openfhe-python-packager/blob/main/build_openfhe_wheel_docker_ubu_24.sh) for Ubuntu 24.04 or use the corresponding script for your operating system (if available).  
   - The script builds a new Docker image and generates the wheel.
   - The packager is cloned from GitHub inside the image, so local changes that are not pushed are not used. Set `PACKAGER_BRANCH` to build with a packager branch other than the default one.
   - Once the build is complete, the script will create a directory named `wheel_<os_name>` (e.g., `wheel_ubuntu_24.04` for Ubuntu 24.04) on your local machine and copy the generated wheel from the docker container to its `dist` subdirectory. Wheels from earlier builds are handled as in the local build.

### Local build

1. Prerequisites:  
   Before building, make sure the following dependencies are installed (**do not clone the repos manually**):
   - For [openfhe-development](https://github.com/openfheorg/openfhe-development): ensure all its dependencies are installed. 
   - For [openfhe-python](https://github.com/openfheorg/openfhe-python): ensure the Python prerequisites described above are available.
2. Build steps:  
   - Adjust the repo tags/settings in [ci-vars.sh](https://github.com/openfheorg/openfhe-python-packager/blob/main/ci-vars.sh) as needed.
   - `OPENFHE_TAG` and `OPENFHE_PYTHON_TAG` can also be branches. A branch is moved to its latest commit on every build; to build a different tag or branch with an existing `./build`, remove the repo's directory in `./build` first.
   - Run [build_openfhe_wheel.sh](https://github.com/openfheorg/openfhe-python-packager/blob/main/build_openfhe_wheel.sh).
   - The built distribution package will be available in the `./build/dist` directory.
   - `./build/dist` is updated only after a successful build. Wheels that are already there are kept; one with the same name as the new wheel is renamed to `<name>_<timestamp>`.
   - The resulting wheel includes an `openfhe/build-config.txt` file with all settings used from ci-vars.sh.
