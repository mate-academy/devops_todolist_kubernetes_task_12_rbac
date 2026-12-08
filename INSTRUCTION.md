# Validate the secrets-reader RBAC

Run commands from the repository root. Prerequisites: Docker, kind, kubectl,
and enough Docker memory for the nodes in `cluster.yml` and the application.
The host ports configured in `cluster.yml` must be available.

## Create the cluster and deploy

```sh
kind create cluster --name rbac-validation --config cluster.yml
kubectl config use-context kind-rbac-validation
bash bootstrap.sh
kubectl rollout status statefulset/mysql -n mysql --timeout=300s
kubectl rollout status deployment/todoapp -n todoapp --timeout=300s
```

`bootstrap.sh` creates the `todoapp` namespace, then applies
`.infrastructure/security/rbac.yml` before creating the application Deployment.
The Deployment already specifies `serviceAccountName: secrets-reader`.
The ServiceAccount, Role, and RoleBinding all belong to `todoapp`. The Role grants
only `list` on core API `secrets` in that namespace.
The application Secret's `DB_NAME` and `DB_HOST` values have also been corrected
to remove trailing newlines that prevent the database connection.

For an existing deployment in this exercise, apply the RBAC, corrected application
Secret, and Deployment, then restart pods to load the corrected environment:

```sh
kubectl apply -f .infrastructure/security/rbac.yml
kubectl apply -f .infrastructure/app/secret.yml
kubectl apply -f .infrastructure/app/deployment.yml
kubectl rollout restart deployment/todoapp -n todoapp
kubectl rollout status deployment/todoapp -n todoapp --timeout=300s
```

## Check the identity and permission boundaries

```sh
kubectl get deployment todoapp -n todoapp \
  -o jsonpath='{.spec.template.spec.serviceAccountName}{"\n"}'
# secrets-reader

kubectl auth can-i list secrets -n todoapp \
  --as=system:serviceaccount:todoapp:secrets-reader
# yes

kubectl auth can-i get secrets -n todoapp \
  --as=system:serviceaccount:todoapp:secrets-reader
# no

kubectl auth can-i create secrets -n todoapp \
  --as=system:serviceaccount:todoapp:secrets-reader
# no

kubectl auth can-i list pods -n todoapp \
  --as=system:serviceaccount:todoapp:secrets-reader
# no

kubectl auth can-i list secrets -n mysql \
  --as=system:serviceaccount:todoapp:secrets-reader
# no
```

The `no` checks intentionally exit with status 1. These impersonation checks
require administrator credentials, as provided by kind.

## List secrets from the Deployment pod

Use the pod's mounted token, namespace, and CA certificate. The shell runs inside
the application container; no administrator kubeconfig or token is copied in.

```sh
kubectl exec -n todoapp deployment/todoapp -c todoapp -- sh -c '
  SA=/var/run/secrets/kubernetes.io/serviceaccount
  NAMESPACE=$(cat "$SA/namespace")
  curl --fail-with-body --silent --show-error --connect-timeout 10 --max-time 30 \
    --cacert "$SA/ca.crt" \
    --header "Authorization: Bearer $(cat "$SA/token")" \
    "https://kubernetes.default.svc/api/v1/namespaces/$NAMESPACE/secrets"
'
```

Expected: HTTP success and a JSON `SecretList` containing `app-secret`.
The container image `ikulyk404/todoapp:4.0.1` must include curl.
Do not use `curl -k`: the mounted CA verifies the API server.

Listing secrets includes their base64-encoded values. For shareable evidence,
keep the same authenticated request but print only the response kind and names:

```sh
kubectl exec -i -n todoapp deployment/todoapp -c todoapp -- sh < docs/list-secrets.sh
```

The script prints the HTTP status, response kind, and secret names, then removes
the temporary response file. The [captured output](docs/rbac-validation.txt) is
shown below and embedded in the PR.

![Authenticated curl from the Deployment pod and RBAC permission checks](docs/rbac-validation.png)

## Validation environment

The evidence uses an isolated kind cluster named `rbac-validation` on Kubernetes
v1.37.0. An existing local cluster occupied the supplied host ports, and Docker
had 4 GiB RAM available. Therefore the validation cluster used a single control
plane with the same `/tmp` to `/data` mount and omitted host port mappings.
The repository RBAC and application Deployment manifests were applied, then the
application container command was temporarily set to `sleep 3600` with its HTTP
probes disabled to isolate RBAC validation from database startup. The container
image, ServiceAccount, environment, and volume mounts were preserved. MySQL was
scaled to zero after the local container runtime stalled during its startup.
These adjustments were not applied to the repository manifests. The evidence
validates RBAC and authenticated API access, not full application startup.

## Cleanup

Delete only the disposable cluster created for this validation:

```sh
kind delete cluster --name rbac-validation
```
