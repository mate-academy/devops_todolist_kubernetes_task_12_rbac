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

## Application setup from source
In the cluster the application runs from a Docker image (see `src/Dockerfile`). To run it outside Kubernetes, Python 3.8 or higher is required. Run the commands from the `src` directory:

1. Install the dependencies:
   ```bash
   cd src
   pip install -r requirements.txt
   ```
2. The settings read the secret key and the database connection from environment variables, the same ones the Deployment sets from the Secret `app-secret` (the values are in `.infrastructure/app/secret.yml`). Export them (Linux, macOS, WSL, Git Bash):
   ```bash
   export SECRET_KEY=<value of SECRET_KEY>
   export DB_NAME=<value of DB_NAME>
   export DB_USER=<value of DB_USER>
   export DB_PASSWORD=<value of DB_PASSWORD>
   export DB_HOST=127.0.0.1
   ```
   The database is the MySQL pod of the cluster. Make it reachable from the host in a separate terminal and keep that terminal open:
   ```bash
   kubectl port-forward -n mysql pod/mysql-0 3306:3306
   ```
3. Create the database schema:
   ```bash
   python manage.py migrate
   ```
4. Start the server:
   ```bash
   python manage.py runserver
   ```
   The application is available at http://localhost:8000 and the API at http://localhost:8000/api/.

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

The screenshots of the output of step 4 and step 5 are attached to the Pull Request.

## Cleanup
```bash
kind delete cluster --name todoapp
```
