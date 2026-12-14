# Deployment Instructions

## Prerequisites

- [kind](https://kind.sigs.k8s.io/) installed
- [kubectl](https://kubernetes.io/docs/tasks/tools/) installed
- Docker running

## Deploy to Kubernetes

Run the bootstrap script:
```bash
bash bootstrap.sh
```

Or manually step by step:
```bash
kind create cluster --config cluster.yml

# MySQL namespace and resources
kubectl apply -f .infrastructure/mysql/ns.yml
kubectl apply -f .infrastructure/mysql/configMap.yml
kubectl apply -f .infrastructure/mysql/secret.yml
kubectl apply -f .infrastructure/mysql/service.yml
kubectl apply -f .infrastructure/mysql/statefulSet.yml

# Todoapp namespace and resources
kubectl apply -f .infrastructure/app/ns.yml
kubectl apply -f .infrastructure/app/pv.yml
kubectl apply -f .infrastructure/app/pvc.yml
kubectl apply -f .infrastructure/app/secret.yml
kubectl apply -f .infrastructure/app/configMap.yml
kubectl apply -f .infrastructure/app/clusterIp.yml
kubectl apply -f .infrastructure/app/nodeport.yml
kubectl apply -f .infrastructure/app/hpa.yml

# RBAC
kubectl apply -f .infrastructure/security/rbac.yml

kubectl apply -f .infrastructure/app/deployment.yml

# Install Ingress Controller
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

kubectl wait --namespace ingress-nginx --for=condition=ready pod --selector=app.kubernetes.io/component=controller --timeout=90s

kubectl apply -f .infrastructure/ingress/ingress.yml
```

## Validate RBAC

Check ServiceAccount, Role and RoleBinding are created:
```bash
kubectl get serviceaccount -n todoapp
kubectl get role -n todoapp
kubectl get rolebinding -n todoapp
```

Expected: `secrets-reader` ServiceAccount, Role and RoleBinding exist.

Verify Deployment uses the ServiceAccount:
```bash
kubectl get deployment todoapp -n todoapp -o jsonpath='{.spec.template.spec.serviceAccountName}'
```

Expected: `secrets-reader`

## Validate Secrets Access from Pod

Wait for the todoapp Deployment to be ready:
```bash
kubectl rollout status deployment/todoapp -n todoapp --timeout=120s
```

Exec into the todoapp pod and list secrets using the Kubernetes API:
```bash
kubectl exec -it -n todoapp deployment/todoapp -- sh -c 'curl -s --cacert /var/run/secrets/kubernetes.io/serviceaccount/ca.crt -H "Authorization: Bearer $(cat /var/run/secrets/kubernetes.io/serviceaccount/token)" https://kubernetes.default.svc/api/v1/namespaces/todoapp/secrets'
```

Expected: JSON response with list of secrets in `todoapp` namespace.

## Validate App is Running

Check all pods are running:
```bash
kubectl get pods -n todoapp
kubectl get pods -n mysql
```

Expected: all pods in `Running` status.

Check Ingress:
```bash
kubectl get ingress -n todoapp
```

Open in browser: http://localhost

Expected: ToDo app is running, no 404 errors in browser console.
