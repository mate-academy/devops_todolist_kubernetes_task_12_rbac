# RBAC: a ServiceAccount that can list secrets

## Prerequisites
Docker, `kind` and `kubectl` installed. Ports 80 and 443 on the host must be free.

## Deploy
Run from the root of the repository (Linux, macOS, WSL or Git Bash):
```bash
bash bootstrap.sh
```
It creates the kind cluster `todoapp` from `cluster.yml`, installs the ingress controller, deploys MySQL and the application and applies `.infrastructure/security/rbac.yml` before the Deployment. The manifest contains:
- ServiceAccount `secrets-reader`;
- Role `secrets-lister`, which allows only `list` on `secrets` in the `todoapp` namespace;
- RoleBinding `secrets-reader-binding`, which binds the Role to the ServiceAccount.

The Deployment `todoapp` uses the ServiceAccount through `serviceAccountName: secrets-reader`.

## How to validate
1. RBAC objects exist:
   ```bash
   kubectl get serviceaccount,role,rolebinding -n todoapp
   ```
   Expected: `secrets-reader`, `secrets-lister` and `secrets-reader-binding`.
2. The Deployment pods use the ServiceAccount:
   ```bash
   kubectl get pods -n todoapp -o jsonpath='{.items[*].spec.serviceAccountName}'
   ```
   Expected: `secrets-reader` for every pod.
3. Check the permissions with `kubectl`:
   ```bash
   kubectl auth can-i list secrets --as=system:serviceaccount:todoapp:secrets-reader -n todoapp
   kubectl auth can-i list pods --as=system:serviceaccount:todoapp:secrets-reader -n todoapp
   ```
   Expected: `yes` for secrets and `no` for pods.
4. List the secrets with `curl` from the Deployment pod, using the ServiceAccount token. The output is filtered so that only the names of the secrets are printed and no secret values are shown.

   Linux, macOS, WSL, Git Bash:
   ```bash
   kubectl exec -n todoapp deployment/todoapp -- sh -c 'TOKEN=$(cat /var/run/secrets/kubernetes.io/serviceaccount/token); curl -sS --cacert /var/run/secrets/kubernetes.io/serviceaccount/ca.crt -H "Authorization: Bearer $TOKEN" https://kubernetes.default.svc/api/v1/namespaces/todoapp/secrets | grep -oE "name.: .[^ ,]+"'
   ```
   Windows PowerShell:
   ```powershell
   kubectl exec -n todoapp deployment/todoapp -- sh -c "curl -sS --cacert /var/run/secrets/kubernetes.io/serviceaccount/ca.crt -H 'Authorization: Bearer '`$(cat /var/run/secrets/kubernetes.io/serviceaccount/token) https://kubernetes.default.svc/api/v1/namespaces/todoapp/secrets | grep -oE 'name.: .[^ ,]+'"
   ```
   Expected: lines such as `name": "app-secret"` for the secrets of the `todoapp` namespace.
5. The permissions are limited: listing pods must be forbidden (remove the `grep` part of the command above and use `/pods` instead of `/secrets`).
   Expected: a JSON with `"status": "Failure"`, `"reason": "Forbidden"` and `"code": 403`.

The screenshot of the output of step 4 is attached to the Pull Request.

## Cleanup
```bash
kind delete cluster --name todoapp
```
