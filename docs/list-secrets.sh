#!/bin/sh
# Print only non-sensitive metadata from the authenticated secrets response.
SA=/var/run/secrets/kubernetes.io/serviceaccount
NAMESPACE=$(cat "$SA/namespace")
curl --fail-with-body --silent --show-error --connect-timeout 10 --max-time 30 \
  --cacert "$SA/ca.crt" \
  --header "Authorization: Bearer $(cat "$SA/token")" \
  --write-out '\nHTTP status: %{http_code}\n' \
  --output /tmp/rbac-secrets.json \
  "https://kubernetes.default.svc/api/v1/namespaces/$NAMESPACE/secrets" &&
python -c 'import json; d=json.load(open("/tmp/rbac-secrets.json")); print("kind:", d["kind"]); print("secrets:", ", ".join(i["metadata"]["name"] for i in d["items"]))'
result=$?
rm -f /tmp/rbac-secrets.json
exit "$result"
