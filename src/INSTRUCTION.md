## 1. Create the cluster
```bash
kind create cluster --name rbac --config cluster.yml
```

## 2. Deploy resources
```bash
bash bootstrap.sh
kubectl get pods -n todoapp
```
Wait until the application pods are Running and Ready.

## 3. Verify RBAC permissions
```bash
kubectl auth can-i list secrets -n todoapp --as=system:serviceaccount:todoapp:secrets-reader
```
Expected result: `yes`.

## 4. List secrets from the application pod
```bash
kubectl exec -it -n todoapp deployment/todoapp -- sh
```
Execute inside the container:
```bash
SA=/var/run/secrets/kubernetes.io/serviceaccount
curl -fsS --cacert "$SA/ca.crt" \
  -H "Authorization: Bearer $(cat "$SA/token")" \
  https://kubernetes.default.svc/api/v1/namespaces/todoapp/secrets \
  | python -c 'import json,sys; print([(s["metadata"]["name"], list(s.get("data", {}))) for s in json.load(sys.stdin)["items"]])'
```

Expected output:
```text
[('app-secret', ['DB_HOST', 'DB_NAME', 'DB_PASSWORD', 'DB_USER', 'SECRET_KEY'])]
```
Take a screenshot of the output and attach it to the PR.
Do not expose secret values or tokens.