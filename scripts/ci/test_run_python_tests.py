import unittest

import run_python_tests as runner


class RunPythonTests(unittest.TestCase):
    def test_finds_tests_in_every_folder(self):
        names = runner.test_files()
        for name in ("scripts/ci/test_run_python_tests.py", "scripts/tests/test_release_credentials.py",
                     "tests/manual/test_quit_shortcut_contract.py",
                     "tools/dayflow-studio-queue/test_server.py"):
            self.assertIn(name, names)

    def test_a_file_that_runs_nothing_fails(self):
        self.assertEqual(runner.problem(0, ""), "ran no tests")
        self.assertEqual(runner.problem(0, "Ran 0 tests in 0.000s\n\nOK\n"), "ran no tests")

    def test_result_follows_the_exit_status(self):
        self.assertIsNone(runner.problem(0, "....\nRan 4 tests in 0.001s\n\nOK\n"))
        self.assertEqual(runner.problem(1, "Ran 4 tests in 0.001s\n\nFAILED\n"), "exit status 1")


if __name__ == "__main__":
    unittest.main()
