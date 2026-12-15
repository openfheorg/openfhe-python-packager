#!/bin/sh

separator()
{
  echo
  echo "==============================================================================="
  echo
}

abort()
{
  MSG=$1
  separator
  echo "ERROR: $MSG"
  echo
  echo "abort."
  exit 1
}

clone()
{
  REPO=$1
  DIR=$2
  separator
  echo "clone $DIR"
  separator
  if [ ! -d $DIR ]; then
    git clone --recurse-submodules $REPO $DIR
  fi
  cd $DIR || abort "clone of $DIR failed"
  cd ..
}

# ATTN: get_install_path MUST NOT print anything else, but ${INSTALL_PATH} !!!
get_install_path()
{
  ROOT=${1}

  INSTALL_DIR="loc-install"
  INSTALL_PATH="$ROOT/$INSTALL_DIR"

  echo "${INSTALL_PATH}"
}

# ATTN: get_wheel_version MUST NOT print anything else, but ${VERSION} !!!
get_wheel_version()
{
  OS_RELEASE=${1}
  OPENFHE_TAG=${2}
  WHEEL_MINOR_VERSION=${3}
  WHEEL_TEST_VERSION=${4}

  VERSION="${OPENFHE_TAG#v}.${WHEEL_MINOR_VERSION}.${OS_RELEASE}"
  if [ -n "${WHEEL_TEST_VERSION}" ]; then
    VERSION="${VERSION}.dev${WHEEL_TEST_VERSION}"
  fi

  echo ${VERSION}
}

# ATTN: get_long_description MUST NOT print anything else, but ${LONG_DESCRIPTION} !!!
get_long_description()
{
  OS_NAME=${1}
  OS_RELEASE=${2}

  LONG_DESCRIPTION="This release requires ${OS_NAME} ${OS_RELEASE}"

  echo ${LONG_DESCRIPTION}
}

# ATTN: get_c_compiler MUST NOT print anything else, but the C compiler !!!
# Returns the C compiler that goes with the given C++ compiler (g++ -> gcc, clang++ -> clang).
# A version suffix and a directory are kept: /usr/bin/clang++-18 -> /usr/bin/clang-18
get_c_compiler()
{
  CXX="$1"
  case "$(basename "$CXX")" in
    clang++*) echo "$CXX" | sed 's|clang++\([^/]*\)$|clang\1|' ;;
    g++*)     echo "$CXX" | sed 's|g++\([^/]*\)$|gcc\1|' ;;
    *)        return 1 ;;
  esac
}

# ATTN: get_cmake_default_args MUST NOT print anything else, but ${CMAKE_DEFAULT_ARGS} !!!
get_cmake_default_args()
{
  ROOT=${1}
  INSTALL_PATH=$(get_install_path ${ROOT})
  # # we have to pass the location of OpenFHE as an argument
  # OpenFHE_DIR=$(python3 -c "import openfhe; print(openfhe.__path__[0] + '/lib/OpenFHE')")

  # CMAKE_DEFAULT_ARGS="-DCMAKE_INSTALL_PREFIX=$INSTALL_PATH -DCMAKE_PREFIX_PATH=$OpenFHE_DIR"

  CMAKE_DEFAULT_ARGS="-DCMAKE_INSTALL_PREFIX=$INSTALL_PATH -DCMAKE_PREFIX_PATH=$INSTALL_PATH"
  echo "${CMAKE_DEFAULT_ARGS}"
}

# Moves a branch that is checked out to its latest commit: a repo that was cloned earlier
# would otherwise be built without the commits added to the branch since then. Nothing is
# fetched for a tag, so a build of released tags works offline.
update_branch()
{
  DIR=${1}
  TAG=${2}

  git rev-parse --verify --quiet "refs/tags/${TAG}" >/dev/null && return 0
  if ! git fetch --quiet origin; then
    echo "WARNING: unable to fetch $DIR; building the commit that is checked out"
    return 0
  fi
  if [ "$(git symbolic-ref --quiet --short HEAD)" = "${TAG}" ] \
     && git rev-parse --verify --quiet "refs/remotes/origin/${TAG}" >/dev/null; then
    git merge --quiet --ff-only "origin/${TAG}" \
        || abort "unable to move $DIR to the latest commit of $TAG; remove it to build $TAG"
  fi
}

# Moves the wheels from one directory to another. A wheel that is already there under the
# same name is kept, but renamed to <name>_<timestamp>, so it no longer matches *.whl.
# Wheels with other names are left alone.
publish_wheels()
{
  SRC_DIR=${1}
  DST_DIR=${2}

  mkdir -p "${DST_DIR}" || abort "unable to create ${DST_DIR}"
  for WHEEL in "${SRC_DIR}"/*.whl; do
    [ -f "${WHEEL}" ] || abort "no wheel found in ${SRC_DIR}"
    DST_WHEEL="${DST_DIR}/$(basename "${WHEEL}")"
    if [ -e "${DST_WHEEL}" ]; then
      OLD_WHEEL="${DST_WHEEL}_$(date +%Y%m%d_%H%M%S)"
      mv "${DST_WHEEL}" "${OLD_WHEEL}" || abort "unable to rename ${DST_WHEEL}"
      echo "WARNING: the previous ${DST_WHEEL} is now ${OLD_WHEEL}"
    fi
    mv "${WHEEL}" "${DST_WHEEL}" || abort "unable to move ${WHEEL} to ${DST_DIR}"
    echo "The wheel is in ${DST_WHEEL}"
  done
}

build_install_tag_with_args()
{
  DIR=${1}
  TAG=${2}
  CMAKE_ARGS=${3}
  PARALELLISM=${4}
  OS_TYPE="$(uname)"

  cd $DIR || abort "unable to cd into $DIR"
    if [ ! -d build ]; then
      separator
      echo "checkout $DIR tag $TAG"
      separator
      git checkout $TAG || abort "unable to checkout $DIR tag $TAG"
      update_branch $DIR $TAG

      mkdir build || abort "unable to create build dir in $DIR"
      cd build || abort "unable to cd into build dir in $DIR"
        separator
        echo "cmake $DIR with cmake args $CMAKE_ARGS"
        separator
        cmake .. $CMAKE_ARGS || abort "cmake of $DIR failed"
        if [ "$OS_TYPE" = "Darwin" ]; then
            cmake .. || abort "cmake#2 of $DIR failed"
        fi
      cd ..
    else
      update_branch $DIR $TAG
      # the tag is checked out only when the build directory is created
      [ "$(git rev-parse HEAD)" = "$(git rev-parse --verify --quiet "${TAG}^{commit}")" ] \
          || abort "$DIR is not at $TAG; remove it to build $TAG"
    fi
    cd build || abort "unable to cd into build dir in $DIR"
      separator
      echo "make $DIR"
      separator
      VERBOSE=1 make -j$PARALELLISM || abort "make of $DIR failed"
      separator
      echo "make install $DIR"
      separator
      make install || abort "install of $DIR failed"
    cd ..
  cd ..
}
