"""Fail closed unless the requested revision passed the full Finami gate."""
import json
import os
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import quote

REQUIRED = {"Build simulator tests once", "regression", "ui-gate"} | {
    f"UI tests {i}/4" for i in range(1, 5)
}


def verify(sha, branch, tip, run, jobs):
    if not (run["path"] == ".github/workflows/build.yml"
            and run["event"] in ("push", "workflow_dispatch")
            and run["head_branch"] == branch
            and run["head_sha"] == sha == tip
            and run["status"] == "completed" and run["conclusion"] == "success"):
        raise ValueError("Wrong revision, branch, workflow or result. Run the full tests.")
    passed = {job["name"] for job in jobs if job["conclusion"] == "success"
              and job["head_sha"] == sha and job["status"] == "completed"}
    missing = {"tested-ipa / " + name for name in REQUIRED} - passed
    if missing:
        raise ValueError(f"Missing successful checks: {sorted(missing)}")


def main():
    run_id, sha, branch = Path(".github/fast-ipa.txt").read_text().split()
    if not (run_id.isdecimal() and re.fullmatch("[0-9a-f]{40}", sha)
            and re.fullmatch("[a-zA-Z0-9_-][a-zA-Z0-9._/-]*", branch)):
        raise ValueError("Expected run ID, full commit SHA and branch")
    repo = os.environ["GITHUB_REPOSITORY"]

    def api(path):
        return json.loads(subprocess.check_output(["gh", "api", f"repos/{repo}/{path}"]))

    route = f"actions/runs/{run_id}"
    run = api(route)
    jobs = api(route + "/jobs?filter=latest&per_page=100")["jobs"]
    tip = api("branches/" + quote(branch, safe=""))["commit"]["sha"]
    verify(sha, branch, tip, run, jobs)
    if len(sys.argv) > 1:
        built = subprocess.check_output(["git", "-C", "source", "rev-parse", "HEAD"], text=True).strip()
        if built != sha:
            raise ValueError("Checkout changed")
    with open(os.environ["GITHUB_OUTPUT"], "a") as output:
        print(f"sha={sha}", file=output)
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as summary:
        print(f"Verified [{branch} @ {sha}](https://github.com/{repo}/actions/runs/{run_id})", file=summary)


if __name__ == "__main__":
    main()
