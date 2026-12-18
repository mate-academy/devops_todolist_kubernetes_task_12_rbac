# Validation

Create a cluster and deploy the app.

```bash
kind create cluster --config cluster.yml
kubectl apply -f .infrastructure/app/ns.yml
kubectl apply -f security/rbac.yml
bash bootstrap.sh
```

Check that the pods are running.

```bash
kubectl get pods -n todoapp
kubectl get pods -n mysql
```

Check the ServiceAccount permissions.

```bash
kubectl auth can-i list secrets -n todoapp --as=system:serviceaccount:todoapp:secrets-reader
```

The result should be `yes`.

To list Secrets from the pod:

```bash
kubectl exec -n todoapp deployment/todoapp -- sh -c '
  SA=/var/run/secrets/kubernetes.io/serviceaccount
  curl -sS --fail --cacert "$SA/ca.crt" \
    -H "Authorization: Bearer $(cat "$SA/token")" \
    -H "Accept: application/json;as=PartialObjectMetadataList;g=meta.k8s.io;v=v1" \
    https://kubernetes.default.svc/api/v1/namespaces/todoapp/secrets
' | python3 -c 'import json,sys; print("\n".join(x["metadata"]["name"] for x in json.load(sys.stdin)["items"]))'
```

You should see `app-secret`.