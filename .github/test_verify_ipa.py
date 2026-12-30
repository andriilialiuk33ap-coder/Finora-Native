import unittest
from verify_ipa import verify, REQUIRED


class Gate(unittest.TestCase):
    def test_gate(self):
        run = dict(path=".github/workflows/build.yml", event="push", head_branch="a",
                   head_sha="abc", status="completed", conclusion="success")
        jobs = [dict(name="tested-ipa / " + n, conclusion="success", status="completed",
                     head_sha="abc") for n in REQUIRED]
        verify("abc", "a", "abc", run, jobs)
        for key, bad in dict(path="other", event="pull_request", head_branch="b",
                             head_sha="def", status="queued", conclusion="failure").items():
            with self.assertRaises(ValueError):
                verify("abc", "a", "abc", {**run, key: bad}, jobs)
        with self.assertRaises(ValueError):
            verify("abc", "a", "new", run, jobs)
        for job in jobs:
            for bad in [dict(conclusion="skipped"), dict(head_sha="other"), dict(conclusion="failure")]:
                with self.assertRaises(ValueError):
                    verify("abc", "a", "abc", run, [j if j != job else {**j, **bad} for j in jobs])


if __name__ == "__main__":
    unittest.main()
