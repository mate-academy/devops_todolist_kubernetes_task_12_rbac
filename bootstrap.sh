#!/bin/bash

set -e

echo "Creating Kind cluster..."
kind create cluster --config cluster.yml --name todoapp-cluster

echo "Labeling worker nodes..."
kubectl label node todoapp-cluster-worker app=mysql --overwrite
kubectl label node todoapp-cluster-worker2 app=mysql --overwrite
kubectl label node todoapp-cluster-worker3 app=mysql --overwrite
kubectl label node todoapp-cluster-worker4 app=todoapp --overwrite
kubectl label node todoapp-cluster-worker5 app=todoapp --overwrite
kubectl label node todoapp-cluster-worker6 app=todoapp --overwrite

echo "Tainting mysql nodes..."
kubectl taint nodes -l app=mysql app=mysql:NoSchedule --overwrite

echo "Applying MySQL resources..."
kubectl apply -f .infrastructure/mysql/ns.yml
kubectl apply -f .infrastructure/mysql/configMap.yml
kubectl apply -f .infrastructure/mysql/secret.yml
kubectl apply -f .infrastructure/mysql/service.yml
kubectl apply -f .infrastructure/mysql/statefulSet.yml

echo "Applying App resources..."
kubectl apply -f .infrastructure/app/ns.yml
kubectl apply -f .infrastructure/app/pv.yml
kubectl apply -f .infrastructure/app/pvc.yml
kubectl apply -f .infrastructure/app/secret.yml
kubectl apply -f .infrastructure/app/configMap.yml
kubectl apply -f .infrastructure/app/clusterIp.yml
kubectl apply -f .infrastructure/app/nodeport.yml
kubectl apply -f .infrastructure/app/hpa.yml

echo "Applying RBAC..."
kubectl apply -f security/rbac.yml

echo "Applying Deployment..."
kubectl apply -f .infrastructure/app/deployment.yml

echo "Installing Ingress Controller..."
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml

echo "Waiting for ingress-nginx to be ready..."
kubectl wait --namespace ingress-nginx \
  --for=condition=ready pod \
  --selector=app.kubernetes.io/component=controller \
  --timeout=180s

echo "Applying Ingress..."
kubectl apply -f .infrastructure/ingress/ingress.yml

echo "Waiting for ToDo app..."
kubectl wait --for=condition=Available deployment/todoapp -n mateapp --timeout=120s

echo "Finding a ToDo app pod..."
POD_NAME=$(kubectl get pods -n mateapp -l app=todoapp -o jsonpath='{.items[0].metadata.name}')
echo "Pod: $POD_NAME"

echo "Listing secrets from inside the pod..."
kubectl exec -n mateapp "$POD_NAME" -- sh -c 'curl -s --cacert /var/run/secrets/kubernetes.io/serviceaccount/ca.crt https://kubernetes.default.svc/api/v1/namespaces/mateapp/secrets -H "Authorization: Bearer $(cat /var/run/secrets/kubernetes.io/serviceaccount/token)"'

echo "Deployment and validation complete."
