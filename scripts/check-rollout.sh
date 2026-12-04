#!/usr/bin/env bash
set -euo pipefail

kube=(kubectl --context "${1:-tiny-http}" --namespace tiny-http)
probe=tiny-http-rollout-probe
deployment=deployment/tiny-http

"${kube[@]}" rollout status "$deployment" --timeout=60s
current_image=$("${kube[@]}" get "$deployment" -o jsonpath='{.spec.template.spec.containers[0].image}')
if [[ "$current_image" != tiny-http-service:1.0 ]]; then
  echo "Apply k8s/service.yaml to restore version 1.0 before running this check." >&2
  exit 1
fi
read -r -a old_pods <<< "$("${kube[@]}" get pods -l app=tiny-http \
  -o jsonpath='{range .items[*]}pod/{.metadata.name}{" "}{end}')"

probe_code=$(cat <<'PY'
import json
import time
from collections import Counter
from http.client import HTTPConnection, HTTPException
from pathlib import Path

stop = Path("/tmp/finish-rollout-probe")
deadline = time.monotonic() + 180
responses = Counter()
failures = 0
while time.monotonic() < deadline and not stop.exists():
    connection = HTTPConnection("tiny-http", 8000, timeout=2)
    try:
        connection.request("GET", "/hello")
        response = connection.getresponse()
        version = response.getheader("X-Service-Version")
        body = json.loads(response.read())
        if response.status != 200 or body != {"message": "Hello, world!"}:
            raise ValueError(f"Unexpected response: {response.status} {body!r}")
        if version not in ("1.0", "2.0"):
            raise ValueError(f"Unexpected version: {version!r}")
        if not responses[version]:
            print(f"Observed version {version}")
        responses[version] += 1
    except (OSError, HTTPException, ValueError) as error:
        failures += 1
        print(f"Request failed: {error}")
    finally:
        connection.close()
    time.sleep(0.05)

print(json.dumps({"successful_requests_by_version": dict(responses), "failed_requests": failures}))
raise SystemExit(0 if stop.exists() and not failures and len(responses) == 2 else 1)
PY
)

"${kube[@]}" run "$probe" --restart=Never --image=tiny-http-service:1.0 --image-pull-policy=Never \
  --overrides='{"spec":{"automountServiceAccountToken":false}}' \
  --command -- python -u -c "$probe_code"

cleanup() {
  "${kube[@]}" logs "$probe" || true
  "${kube[@]}" delete pod "$probe" --wait=false || true
}
trap cleanup EXIT

"${kube[@]}" wait "pod/$probe" --for=condition=Ready --timeout=60s
for attempt in {1..20}; do
  if "${kube[@]}" logs "$probe" | grep -Fx 'Observed version 1.0'; then
    break
  fi
  if [[ "$attempt" == 20 ]]; then
    echo "The probe did not reach version 1.0 through the Kubernetes Service." >&2
    exit 1
  fi
  sleep 1
done

"${kube[@]}" set image "$deployment" web=tiny-http-service:2.0
"${kube[@]}" rollout status "$deployment" --timeout=90s
"${kube[@]}" wait --for=delete --timeout=30s "${old_pods[@]}"
sleep 2
"${kube[@]}" exec "$probe" -- touch /tmp/finish-rollout-probe
"${kube[@]}" wait "pod/$probe" --for=jsonpath='{.status.phase}'=Succeeded --timeout=15s
