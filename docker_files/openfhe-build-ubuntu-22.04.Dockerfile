# Use Ubuntu 22.04 as the base image and set the correct OS description in ci-vars.sh below
FROM ubuntu:22.04

# Set environment variable to disable interactive prompts during package installs
ENV DEBIAN_FRONTEND=noninteractive

# ci-vars.sh overrides
ARG OPENFHE_TAG_ARG
ARG OPENFHE_PYTHON_TAG_ARG
ARG WHEEL_MINOR_VERSION_ARG
ARG WHEEL_TEST_VERSION_ARG
ARG ADDL_CMAKE_FLAGS_ARG
ARG PARALELLISM_ARG
ARG PYTHON_VERSION_ARG
ARG CXX_COMPILER_ARG

# Update package lists and install essential utilities (optional)
RUN apt-get update && apt-get install -y \
        git \
        vim \
        && rm -rf /var/lib/apt/lists/*
RUN apt-get update && apt-get install -y \
        build-essential \
        cmake \
        && rm -rf /var/lib/apt/lists/*
# Install the compiler selected in ci-vars.sh unless it is the default g++, which comes with
# build-essential. clang++ also needs the LLVM OpenMP runtime: clang++-18 -> clang-18, libomp-18-dev
RUN case "${CXX_COMPILER_ARG}" in \
        clang++*) \
            COMPILER_SUFFIX="${CXX_COMPILER_ARG#clang++}" && \
            apt-get update && apt-get install -y "clang${COMPILER_SUFFIX}" "libomp${COMPILER_SUFFIX}-dev" ;; \
        g++-*) \
            apt-get update && apt-get install -y "${CXX_COMPILER_ARG}" ;; \
    esac \
    && rm -rf /var/lib/apt/lists/*
# Use the version from ci-vars.sh when set; otherwise use Ubuntu's default Python.
RUN if [ -n "${PYTHON_VERSION_ARG}" ]; then \
        apt-get update && apt-get install -y software-properties-common && \
        add-apt-repository -y ppa:deadsnakes/ppa && \
        apt-get update && apt-get install -y \
            python${PYTHON_VERSION_ARG} \
            python${PYTHON_VERSION_ARG}-venv \
            python${PYTHON_VERSION_ARG}-dev; \
    else \
        apt-get update && apt-get install -y python3 python3-venv python3-dev; \
    fi \
    && rm -rf /var/lib/apt/lists/*

# Set a working directory inside the container (optional)
WORKDIR /root

# clone openfhe-python-packager to /root. PACKAGER_BRANCH_ARG selects the packager
# branch/tag the wheel is built with (default: the default branch); without it, local
# packager changes would silently not apply to docker-built wheels.
# PACKAGER_COMMIT_ARG is the commit that branch is at: docker would otherwise reuse this
# layer after new commits were added to the branch.
ARG PACKAGER_BRANCH_ARG=HEAD
ARG PACKAGER_COMMIT_ARG
RUN git clone https://github.com/openfheorg/openfhe-python-packager.git \
    && cd openfhe-python-packager \
    && git checkout "${PACKAGER_COMMIT_ARG:-${PACKAGER_BRANCH_ARG}}"

# Set the default command to run when the container starts
### CMD ["/bin/bash"]

# prepare to build the wheel
WORKDIR /root/openfhe-python-packager

# for testing purposes:
# # # RUN git fetch origin; git pull origin; git status
# # # RUN git checkout docker-build

# override ci-vars.sh with the correct os name and release
RUN sed -i "s|^OS_NAME=.*|OS_NAME=Ubuntu|" /root/openfhe-python-packager/ci-vars.sh
RUN sed -i "s|^OS_RELEASE=.*|OS_RELEASE=22.04|" /root/openfhe-python-packager/ci-vars.sh
# other ci-vars.sh overrides
RUN sed -i "s|^OPENFHE_TAG=.*|OPENFHE_TAG=${OPENFHE_TAG_ARG}|" /root/openfhe-python-packager/ci-vars.sh && \
    sed -i "s|^OPENFHE_PYTHON_TAG=.*|OPENFHE_PYTHON_TAG=${OPENFHE_PYTHON_TAG_ARG}|" /root/openfhe-python-packager/ci-vars.sh && \
    sed -i "s|^WHEEL_MINOR_VERSION=.*|WHEEL_MINOR_VERSION=${WHEEL_MINOR_VERSION_ARG}|" /root/openfhe-python-packager/ci-vars.sh && \
    sed -i "s|^WHEEL_TEST_VERSION=.*|WHEEL_TEST_VERSION=${WHEEL_TEST_VERSION_ARG}|" /root/openfhe-python-packager/ci-vars.sh && \
    sed -i "s|^ADDL_CMAKE_FLAGS=.*|ADDL_CMAKE_FLAGS=\"${ADDL_CMAKE_FLAGS_ARG}\"|" /root/openfhe-python-packager/ci-vars.sh && \
    sed -i "s|^\\( *\\)PARALELLISM=.*|\\1PARALELLISM=${PARALELLISM_ARG}|" /root/openfhe-python-packager/ci-vars.sh && \
    sed -i "s|^PYTHON_VERSION=.*|PYTHON_VERSION=${PYTHON_VERSION_ARG}|" /root/openfhe-python-packager/ci-vars.sh && \
    sed -i "s|^CXX_COMPILER=.*|CXX_COMPILER=${CXX_COMPILER_ARG}|" /root/openfhe-python-packager/ci-vars.sh

# build the wheel. SOURCES_COMMITS_ARG holds the commits OPENFHE_TAG and OPENFHE_PYTHON_TAG
# are at: docker would otherwise reuse this layer after a branch got new commits.
ARG SOURCES_COMMITS_ARG
RUN echo "Building the wheel from: ${SOURCES_COMMITS_ARG:-the tags in ci-vars.sh}" \
    && /root/openfhe-python-packager/build_openfhe_wheel.sh

