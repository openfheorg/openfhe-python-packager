import os
import subprocess
import sys
from setuptools import Distribution, find_packages, setup


class BinaryDistribution(Distribution):
    """Mark the prebuilt OpenFHE extension as platform-specific."""

    def has_ext_modules(self):
        return True


def get_ci_vars(filepath):
    ci_vars = {}
    with open(filepath, 'r') as f:
        for line in f:
            # leading/trailing whitespace
            line = line.strip()
            # empty lines or comments
            if not line or line.startswith('#'):
                continue

            if '=' in line:
                key, value = line.split('=', 1)
                ci_vars[key.strip()] = value.strip()

    return ci_vars

# get values from ci-vars.sh
filepath = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ci-vars.sh")
ci_vars = get_ci_vars(filepath)

def get_install_requires():
    # Dependency ownership lives in the openfhe-python repo itself: its
    # requirements.txt (read from the checkout this build cloned) becomes the
    # wheel's install_requires. Tags that predate the file fall back to no
    # dependencies, matching the metadata of the wheels built before it existed.
    req_file = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                            "build", "openfhe-python", "requirements.txt")
    if not os.path.exists(req_file):
        return []
    with open(req_file, 'r') as f:
        return [line.split('#', 1)[0].strip() for line in f
                if line.split('#', 1)[0].strip()]
###
def call_common_function(name, *args):
    """Return the output of a function from scripts/common-functions.sh."""
    root = os.path.dirname(os.path.abspath(__file__))
    result = subprocess.run(
        ["sh", "-c", '. ./scripts/common-functions.sh && "$@"', "sh", name, *args],
        cwd=root, capture_output=True, text=True)
    output = result.stdout.strip()
    if result.returncode != 0 or not output:
        raise RuntimeError(f"{name} failed: {result.stderr.strip()}")
    return output

###################################################################################

# WHEEL_TEST_VERSION is optional: it is set only for test/dev wheels
version = call_common_function("get_wheel_version", ci_vars["OS_RELEASE"], ci_vars["OPENFHE_TAG"],
                               ci_vars["WHEEL_MINOR_VERSION"], ci_vars.get("WHEEL_TEST_VERSION", ""))
long_description = call_common_function("get_long_description", ci_vars["OS_NAME"], ci_vars["OS_RELEASE"])
setup(
    distclass=BinaryDistribution,
    name='openfhe',
    version=version,
    description='Python wrapper for OpenFHE C++ library.',
    long_description=long_description,
    long_description_content_type='text/markdown',  # format
    author='OpenFHE Team',
    author_email='contact@openfhe.org',
    url='https://github.com/openfheorg/openfhe-python',
    license='BSD-2-Clause',
    packages=find_packages(where='build/wheel-root'),
    package_dir={'': 'build/wheel-root'},
    include_package_data=True,
    package_data={
        'openfhe': ['lib/*.so', 'lib/*.so.1', 'lib/*.dylib', '*.so', 'build-config.txt'],
        # 'openfhe': ['lib/*.so', 'lib/*.so.1', '*.so', 'build-config.txt', 'lib/OpenFHE/*.cmake'],
    },
    install_requires=get_install_requires(),
    python_requires=f">={sys.version_info.major}.{sys.version_info.minor}",
    classifiers=[
        "Operating System :: POSIX :: Linux",
        "Operating System :: MacOS :: MacOS X",
        # add other classifiers as needed
    ],
    zip_safe=False,
)

