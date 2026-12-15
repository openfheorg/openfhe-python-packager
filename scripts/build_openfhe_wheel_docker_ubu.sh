#!/bin/sh

. ./ci-vars.sh
. ./scripts/common-functions.sh

# Usage:
#   ./ubuntu.sh <OS_RELEASE>
# Example:
#   ./ubuntu.sh 22.04
#
OS_NAME="ubuntu"
if [ $# -eq 0 ]; then
    echo "Usage: $0 <OS_RELEASE>  e.g. 22.04, 24.04" >&2
#   echo "Or create symplinks and call via symlink named ubuntu22.sh / ubuntu24.sh ..." >&2
    exit 2
fi
OS_RELEASE="$1"

LOCAL_DIR="./wheel_${OS_NAME}_${OS_RELEASE}"

# Docker reuses a layer for as long as its arguments do not change, and a branch name does
# not change when the branch gets new commits. Resolve the branches to commits, so that
# the layers that clone the packager and build the wheel are rebuilt when they move.
# ATTN: get_remote_commit MUST NOT print anything else, but the commit !!!
get_remote_commit()
{
  git ls-remote "${1}" "${2}" 2>/dev/null | head -n 1 | cut -f 1
}
PACKAGER_COMMIT=$(get_remote_commit https://github.com/openfheorg/openfhe-python-packager.git "${PACKAGER_BRANCH:-HEAD}")
SOURCES_COMMITS="$(get_remote_commit https://github.com/openfheorg/openfhe-development.git "${OPENFHE_TAG}")"
SOURCES_COMMITS="${SOURCES_COMMITS} $(get_remote_commit https://github.com/openfheorg/openfhe-python.git "${OPENFHE_PYTHON_TAG}")"

# build the docker and the wheel in that docker
CONTAINER_NAME="openfhe-build:${OS_NAME}_${OS_RELEASE}"
DOCKER_FILE="openfhe-build-${OS_NAME}-${OS_RELEASE}.Dockerfile"
echo "===== Building ${CONTAINER_NAME} from ${DOCKER_FILE}"

# Build image (override with values from your local ci-vars)
docker build                                                     \
    -f "docker_files/${DOCKER_FILE}"                             \
    -t "${CONTAINER_NAME}"                                       \
    --build-arg OPENFHE_TAG_ARG="${OPENFHE_TAG}"                 \
    --build-arg OPENFHE_PYTHON_TAG_ARG="${OPENFHE_PYTHON_TAG}"   \
    --build-arg WHEEL_MINOR_VERSION_ARG="${WHEEL_MINOR_VERSION}" \
    --build-arg WHEEL_TEST_VERSION_ARG="${WHEEL_TEST_VERSION}"   \
    --build-arg ADDL_CMAKE_FLAGS_ARG="${ADDL_CMAKE_FLAGS}"       \
    --build-arg PARALELLISM_ARG="${PARALELLISM}"                 \
    --build-arg PYTHON_VERSION_ARG="${PYTHON_VERSION}"           \
    --build-arg CXX_COMPILER_ARG="${CXX_COMPILER}"               \
    --build-arg PACKAGER_BRANCH_ARG="${PACKAGER_BRANCH:-HEAD}"   \
    --build-arg PACKAGER_COMMIT_ARG="${PACKAGER_COMMIT}"         \
    --build-arg SOURCES_COMMITS_ARG="${SOURCES_COMMITS}"         \
    . --progress=plain || abort "${CONTAINER_NAME} failed"

# Copy the wheel to a staging directory on the local machine first: the wheels that are
# already in ${LOCAL_DIR} are not touched until the new one is here.
mkdir -p -m 777 "${LOCAL_DIR}" || abort "unable to create ${LOCAL_DIR}"
STAGING_DIR="${LOCAL_DIR}/dist_new"
rm -rf "${STAGING_DIR}"

# Unique temp container name to avoid collisions
TMP_CONT="temp-container-${OS_NAME}-${OS_RELEASE}-$(date +%s)"
docker create --name "${TMP_CONT}" "${CONTAINER_NAME}" >/dev/null || abort "unable to create ${TMP_CONT}"
docker cp "${TMP_CONT}:/root/openfhe-python-packager/build/dist" "${STAGING_DIR}"
COPIED=$?

# cleanup
docker rm "${TMP_CONT}" >/dev/null
[ "${COPIED}" -eq 0 ] || abort "unable to copy the wheel from ${CONTAINER_NAME}"

publish_wheels "${STAGING_DIR}" "${LOCAL_DIR}/dist"
rmdir "${STAGING_DIR}"

# change the owner (fix the ownership) of all files in the current directory from root to the local user
[ -z "${SUDO_USER:-}" ] || chown -R "$SUDO_USER" "${LOCAL_DIR}"
