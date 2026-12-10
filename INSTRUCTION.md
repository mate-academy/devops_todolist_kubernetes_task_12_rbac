# How to validate the RBAC changes

## What was added

`.infrastructure/security/rbac.yml` contains three objects in the `todoapp` namespace:

- **ServiceAccount** `secrets-reader`: the identity the app pods run as.
- **Role** `secrets-reader`: allows only one action, `list` on `secrets`.
- **RoleBinding** `secrets-reader-binding`: gives that Role to that ServiceAccount.

The `todoapp` Deployment uses this ServiceAccount (`serviceAccountName: secrets-reader`).

## 1. Create the cluster and deploy

```bash
kind create cluster --config cluster.yml
bash bootstrap.sh
```

> On Windows PowerShell, `bash` may start WSL instead of Git Bash. If it fails, run
> `& "C:\Program Files\Git\bin\bash.exe" bootstrap.sh`.

Wait until both app pods are `1/1 Running` (this can take a few minutes while MySQL starts):

```bash
kubectl get pods -n todoapp -w
```

## 2. Check the RBAC objects exist

```bash
kubectl get serviceaccount,role,rolebinding -n todoapp
```

You should see `secrets-reader`, `secrets-reader` and `secrets-reader-binding`.

## 3. Check the permissions

```bash
kubectl auth can-i list secrets -n todoapp --as=system:serviceaccount:todoapp:secrets-reader
# yes

kubectl auth can-i list pods -n todoapp --as=system:serviceaccount:todoapp:secrets-reader
# no
```

The ServiceAccount can list secrets and nothing else.

## 4. List secrets from inside a pod

Open a shell in one of the app pods:

```bash
kubectl exec -it deploy/todoapp -n todoapp -- sh
```

Inside the pod, call the Kubernetes API with the pod's own ServiceAccount token:

```sh
APISERVER=https://kubernetes.default.svc
SERVICEACCOUNT=/var/run/secrets/kubernetes.io/serviceaccount
TOKEN=$(cat ${SERVICEACCOUNT}/token)
CACERT=${SERVICEACCOUNT}/ca.crt
curl --cacert ${CACERT} --header "Authorization: Bearer ${TOKEN}" -X GET ${APISERVER}/api/v1/namespaces/todoapp/secrets
```

**Expected result:** a JSON response with `"kind": "SecretList"` that includes `app-secret`.

For comparison, the same request for pods should be denied with `403 Forbidden`:

```sh
curl --cacert ${CACERT} --header "Authorization: Bearer ${TOKEN}" -X GET ${APISERVER}/api/v1/namespaces/todoapp/pods
```
