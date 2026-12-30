## 1. Створити кластер

```bash
kind create cluster --config cluster.yml
```

## 2. Застосувати маніфести
```bash
bash bootstrap.sh
```

## 3. Перевірити поди

```bash
kubectl get pods -n todoapp  
```

Очікуваний результат: усі поди `todoapp` мають статус `Running` і `1/1` у колонці `READY`.

## 4. Отримати список секретів із пода

Перевірити, що Deployment використовує ServiceAccount `secrets-reader`:

```bash
kubectl get deployment todoapp -n todoapp -o jsonpath='{.spec.template.spec.serviceAccountName}'
```

Очікуваний результат: `secrets-reader`.

Зайти в под, створений цим Deployment:

```bash
kubectl exec -it deploy/todoapp -n todoapp -- sh
```

Усередині пода створити змінні та виконати запит:

```bash
APISERVER=https://kubernetes.default.svc
SERVICEACCOUNT=/var/run/secrets/kubernetes.io/serviceaccount
TOKEN=$(cat ${SERVICEACCOUNT}/token)
CACERT=${SERVICEACCOUNT}/ca.crt
curl --cacert ${CACERT} --header "Authorization: Bearer ${TOKEN}" -X GET ${APISERVER}/api/v1/namespaces/todoapp/secrets
```

Очікуваний результат: API Server повертає відповідь із `"kind": "SecretList"`, а в списку є секрет `app-secret`. Помилки `403 Forbidden` немає.

Deployment використовує ServiceAccount `secrets-reader`: поле `serviceAccountName` у `.infrastructure/app/deployment.yml`.

![Список секретів](secrets-list.png)