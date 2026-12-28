"""Run with: python3 -m unittest discover -s tests -p 'test_mysql84*.py'."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


INSTALLER = Path(__file__).resolve().parents[1] / "include/mysql-8.4.sh"


class MySQL84SourceToolchainTest(unittest.TestCase):
    def setUp(self):
        self.scratch = tempfile.TemporaryDirectory()
        self.addCleanup(self.scratch.cleanup)
        self.bin = Path(self.scratch.name)
        self.compiler("gcc", "#define __GNUC__ 10")
        self.compiler("g++", "#define __GNUC__ 10")
        self.env = os.environ.copy()
        self.env.pop("CC", None)
        self.env.pop("CXX", None)
        self.env["PATH"] = str(self.bin) + os.pathsep + os.defpath

    def compiler(self, name, macros, status=0):
        path = self.bin / name
        path.write_text("#!/bin/sh\ncat <<'MACROS'\n" + macros +
                        "\nMACROS\nexit " + str(status) + "\n")
        path.chmod(0o755)
        return str(path)

    def run_check(self, body=None, **overrides):
        self.env.update(overrides)
        if body is None:
            body = ('MySQL84_Source_Toolchain || exit $?; '
                    'printf "%s\\n%s\\n" "$mysql84_source_cc" "$mysql84_source_cxx"')
        return subprocess.run(
            ["bash", "-c", 'set -o pipefail; source "$1"; ' + body,
             "toolchain-test", str(INSTALLER)],
            env=self.env, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            check=False,
        )

    def test_gcc_10_from_path_is_used(self):
        result = self.run_check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(result.stdout.splitlines(),
                         [str(self.bin / "gcc"), str(self.bin / "g++")])

    def test_explicit_compiler_paths_override_old_path_compilers(self):
        self.compiler("gcc", "#define __GNUC__ 4")
        self.compiler("g++", "#define __GNUC__ 4")
        cc = self.compiler("selected-cc", "#define __GNUC__ 13")
        cxx = self.compiler("selected-cxx", "#define __GNUC__ 13")
        result = self.run_check(CC=cc, CXX=cxx)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(result.stdout.splitlines(), [cc, cxx])

    def test_gcc_4_and_9_are_rejected(self):
        for major in (4, 9):
            with self.subTest(major=major):
                self.compiler("g++", "#define __GNUC__ " + str(major))
                result = self.run_check()
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("GCC 10+ or Clang 14+", result.stdout)

    def test_clang_version_is_not_mistaken_for_its_gcc_compatibility_version(self):
        for major, expected in ((13, 1), (14, 0)):
            with self.subTest(major=major):
                self.compiler("g++", "#define __GNUC__ 4\n#define __clang__ 1\n"
                              "#define __clang_major__ " + str(major))
                self.assertEqual(self.run_check().returncode, expected)

    def test_missing_compiler_has_actionable_error(self):
        result = self.run_check(CXX=str(self.bin / "missing"))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Set CC and CXX", result.stdout)

    def test_failed_preprocessor_is_not_accepted(self):
        self.compiler("g++", "#define __GNUC__ 13", status=1)
        result = self.run_check()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Cannot query", result.stdout)

    def test_unknown_compiler_is_rejected(self):
        self.compiler("g++", "#define OTHER_COMPILER 99")
        self.assertNotEqual(self.run_check().returncode, 0)

    def test_source_rejection_precedes_install_side_effects(self):
        self.compiler("g++", "#define __GNUC__ 4")
        # The first pushd precedes account and directory changes. Abort there
        # if reached, so this regression test is safe even when the guard breaks.
        result = self.run_check(
            'pushd() { exit 99; }; dbinstallmethod=2; Install_MySQL84')
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)

    def test_binary_install_does_not_require_source_compiler(self):
        result = self.run_check(
            'pushd() { exit 99; }; dbinstallmethod=1; Install_MySQL84',
            CXX=str(self.bin / "missing"))
        self.assertEqual(result.returncode, 99, result.stdout + result.stderr)

    def test_failed_build_stops_before_installation_and_restores_directory(self):
        work = self.bin / "work"
        (work / "src/mysql-test").mkdir(parents=True)
        for stage, expected, calls in (
                ("configure", 42, "configure"),
                ("build", 43, "configure\n-j 2"),
                ("install", 44, "configure\n-j 2\ninstall")):
            with self.subTest(stage=stage):
                trace = work / "trace"
                trace.write_text("")
                result = self.run_check('''
                    id() { return 0; }; chown() { return 0; }; tar() { return 0; }
                    cmake() {
                      echo configure >> "$TRACE"
                      [ "$FAIL_STAGE" != configure ] || return 42
                    }
                    cmake3() { cmake "$@"; }
                    make() {
                      echo "$*" >> "$TRACE"
                      if [ "$1" = install ]; then
                        [ "$FAIL_STAGE" != install ] || return 44
                      else
                        [ "$FAIL_STAGE" != build ] || return 43
                      fi
                    }
                    oneinstack_dir="$WORK"; mysql_install_dir="$WORK/install"
                    mysql_data_dir="$WORK/data"; mysql84_ver=test
                    boost_mysql84_ver=1.2.3; dbinstallmethod=2; THREAD=2
                    original_dir=$PWD
                    Install_MySQL84; status=$?
                    [ "$PWD" = "$original_dir" ] || exit 98
                    exit "$status"
                    ''', WORK=str(work), TRACE=str(trace), FAIL_STAGE=stage)
                self.assertEqual(result.returncode, expected,
                                 result.stdout + result.stderr)
                self.assertEqual(trace.read_text().strip(), calls)


if __name__ == "__main__":
    unittest.main()
