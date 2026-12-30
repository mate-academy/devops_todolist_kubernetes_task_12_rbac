# ToDo App RBAC

## Prerequisites
- Kind installed
- `kubectl` configured

## Deploy

```bash
chmod +x bootstrap.sh
./bootstrap.sh
```

## Validate RBAC Resources

```bash
kubectl get serviceaccount -n mateapp
kubectl get role -n mateapp
kubectl get rolebinding -n mateapp
```

Expected: ServiceAccount `todoapp-sa`, Role `secret-list-role`, RoleBinding `secret-list-binding` exist.

Check Role permissions:

```bash
kubectl describe role -n mateapp secret-list-role
```

Expected: `Resources: secrets`, `Verbs: list`.

## Validate Deployment Uses the ServiceAccount

```bash
kubectl get deployment -n mateapp todoapp -o jsonpath='{.spec.template.spec.serviceAccountName}'
```

Expected: `todoapp-sa`.

## Validate Listing Secrets from the Pod

Find the pod name:

```bash
kubectl get pods -n mateapp -l app=todoapp
```

Then run curl inside the pod to list secrets via the Kubernetes API:

```bash
kubectl exec -n mateapp <pod-name> -- sh -c 'curl -s --cacert /var/run/secrets/kubernetes.io/serviceaccount/ca.crt https://kubernetes.default.svc/api/v1/namespaces/mateapp/secrets -H "Authorization: Bearer $(cat /var/run/secrets/kubernetes.io/serviceaccount/token)"'
```

Expected: a JSON response containing the list of secrets in namespace `mateapp` (e.g. `app-secret`).

If the output is a `403 Forbidden`, check that the RoleBinding references the correct ServiceAccount and Role, and that the ServiceAccount is set in the Deployment.

## Troubleshooting

```bash
kubectl describe rolebinding -n mateapp secret-list-binding
kubectl auth can-i list secrets -n mateapp --as=system:serviceaccount:mateapp:todoapp-sa
```

Expected for `auth can-i`: `yes`.
