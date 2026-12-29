"""Compare read-only Firestore Admin and Storage JSON with the checked-in defaults."""

import argparse
import json
import re
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]


def expected_policies():
    # Accept the module's literal map only. A new expression needs review.
    source = (ROOT / "infra/terraform/modules/firestore/variables.tf").read_text()
    block = source.split('variable "ttl_fields" {', 1)[1].split('\n}', 1)[0]
    body = re.sub(r'#.*', '', block).split('default = {', 1)[1].strip()
    item = re.compile(
        r'\w+\s*=\s*\{\s*collection\s*=\s*"(\w+)"\s*field\s*=\s*"(\w+)"\s*\}'
    )
    policies = item.findall(body)
    if not policies or item.sub('', body).strip() != '}' or len(set(policies)) != len(policies):
        raise ValueError("Review the ttl_fields map")
    return set(policies)


def verify(project, fields, bucket):
    if not isinstance(fields, list):
        raise ValueError("Expected a Firestore fields list")
    prefix = f"projects/{project}/databases/(default)/collectionGroups/"
    active = Counter()
    expected = expected_policies()
    for field in fields:
        name = field["name"]
        if not name.startswith(prefix):
            raise ValueError("Unexpected project or database")
        group, key = name[len(prefix):].split("/fields/")
        if field["ttlConfig"]["state"] != "ACTIVE":
            raise ValueError("Inactive TTL policy")
        active[group, key] += 1
    if active != Counter(expected):
        missing = sorted(group for group, key in expected if active[group, key] != 1)
        raise ValueError("Unexpected, missing or duplicate TTL policies. Check " +
                         (", ".join(missing) if missing else "extra policies"))
    if bucket["name"] != project + "-media":
        raise ValueError("Unexpected serving bucket")
    iam = bucket["iamConfiguration"]
    if (iam["publicAccessPrevention"] != "enforced" or
            iam["uniformBucketLevelAccess"]["enabled"] is not True):
        raise ValueError("Verify private bucket and uniform access")
    if str(bucket.get("softDeletePolicy", {}).get("retentionDurationSeconds", 0)) != "0":
        raise ValueError("Unexpected soft delete retention")
    deletes = [rule["condition"] for rule in bucket["lifecycle"]["rule"]
               if rule["action"]["type"] == "Delete"]
    if (deletes != [{"daysSinceCustomTime": 1}] or
            type(deletes[0]["daysSinceCustomTime"]) is not int):
        raise ValueError("Review media lifecycle delete conditions")
    return len(expected)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project")
    parser.add_argument("fields", type=Path)
    parser.add_argument("bucket", type=Path)
    args = parser.parse_args()
    try:
        count = verify(args.project, json.loads(args.fields.read_text()),
                       json.loads(args.bucket.read_text()))
    except (KeyError, IndexError, AttributeError, TypeError, OSError, json.JSONDecodeError):
        parser.exit(1, "Invalid or incomplete configuration export.\n")
    except ValueError as error:
        parser.exit(1, f"Retention check failed. {error}\n")
    print(datetime.now(timezone.utc).isoformat(), f"{count} matching active TTL policies.")
    print("Serving bucket access and retirement rule match. Verify actual deletion and holds separately.")
