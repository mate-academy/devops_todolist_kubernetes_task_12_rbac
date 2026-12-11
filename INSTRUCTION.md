# Listing Kubernetes Secrets from the ToDo Deployment with RBAC

## Configuration

This assignment grants the ToDo application permission to list Secrets in the `todoapp` namespace. The command examples follow `THEORY.md`, adapted to this repository.

| Resource | Manifest | Configuration |
| --- | --- | --- |
| ServiceAccount `secrets-reader` | `security/rbac.yml` | Namespace `todoapp` |
| Role `secrets-reader` | `security/rbac.yml` | Core API group (`apiGroups: [""]`), resource `secrets`, verb `list` |
| RoleBinding `secrets-reader-binding` | `security/rbac.yml` | Binds the Role to ServiceAccount `todoapp/secrets-reader` in `todoapp` |
| Deployment `todoapp` | `.infrastructure/app/deployment.yml` | Uses `spec.template.spec.serviceAccountName: secrets-reader`; container `todoapp`; image `ikulyk404/todoapp:4.0.1` |
| StatefulSet `mysql` | `.infrastructure/mysql/statefulSet.yml` | Namespace `mysql`; image `mysql:8.0`; two replicas |

The Role grants no access to Secrets in `mysql`. Listing a collection uses the RBAC verb `list`, even though the HTTP method is `GET`. Reading an individual Secret by name would require `get`, which this Role does not grant.

## Prepare and Deploy

Use your fork of the repository. Run host commands from the repository root containing `cluster.yml`, `bootstrap.sh`, and `.infrastructure/`.

Required tools: Docker with a running daemon, `kind`, `kubectl`, and Bash. Provide sufficient host resources and network access to download cluster and workload images. Host ports `80`, `443`, `30007`, and `30008` must be available for the configured kind port mappings. The in-container API check requires `sh`, `curl`, and `python`.

**Changes infrastructure and the current kubectl context:**

```bash
bash bootstrap.sh
```

The script creates cluster `kind` from `cluster.yml` if absent, selects context `kind-kind`, and waits for ready nodes. It deploys MySQL and the application dependencies, creates namespace `todoapp`, applies `security/rbac.yml`, and then applies the ToDo Deployment. Creating the ServiceAccount before its Pods prevents a missing-ServiceAccount startup failure. Ingress installation is commented out and is not needed for this RBAC check.

The cluster creation command used by the script is:

```bash
# Changes infrastructure; explanatory extract, not an additional step.
kind create cluster --name kind --config cluster.yml --wait 120s
```

An existing cluster is reused; changes to `cluster.yml` are not retroactively applied to it. The current file defines one control-plane node and four workers.

For an already prepared cluster where only RBAC and the Deployment need updating, use this alternative instead of rerunning the full script:

```bash
# Changes infrastructure. Context kind-kind must already exist.
kubectl --context kind-kind apply -f .infrastructure/app/ns.yml
kubectl --context kind-kind apply -f security/rbac.yml
kubectl --context kind-kind apply -f .infrastructure/app/deployment.yml
```

## Validate Readiness

**Purpose:** confirm the cluster and supporting workloads are available.

```bash
kubectl --context kind-kind get nodes
kubectl --context kind-kind get pods -n mysql
kubectl --context kind-kind get pods -n todoapp -l app=todoapp
kubectl --context kind-kind rollout status deployment/todoapp -n todoapp --timeout=180s
```

**Expected:** five `Ready` nodes for a cluster created from the current configuration; `mysql-0` and `mysql-1` are `Running` and ready; application Pods are `Running` and ready; the rollout completes successfully. The application HPA can change the replica count.

**If different:** investigate startup, image, storage, or readiness failures before entering a container. A different node count can indicate a reused cluster configuration. Readiness alone does not prove permission to list Secrets.

## Validate RBAC and the Pod Identity

**Purpose:** inspect the configured account, permissions, and binding using the theory's `get` and `describe` patterns.

```bash
kubectl --context kind-kind get serviceaccount secrets-reader -n todoapp
kubectl --context kind-kind describe role secrets-reader -n todoapp
kubectl --context kind-kind describe rolebinding secrets-reader-binding -n todoapp
```

**Expected:** the account exists; the Role allows `list` on `secrets`; the binding references `Role/secrets-reader` and subject `ServiceAccount secrets-reader` in namespace `todoapp`. Missing resources or mismatched names/namespaces mean the RBAC configuration is incomplete in the selected cluster.

**Purpose:** confirm both the Deployment template and the actual Pods use the account.

```bash
kubectl --context kind-kind get deployment todoapp -n todoapp -o 'jsonpath={.spec.template.spec.serviceAccountName}{"\n"}'
kubectl --context kind-kind get pods -n todoapp -l app=todoapp -o 'custom-columns=NAME:.metadata.name,SERVICEACCOUNT:.spec.serviceAccountName,PHASE:.status.phase'
```

**Expected:** `secrets-reader` in the template and on each current application Pod. `default` or another account indicates an unapplied template or an incomplete rollout.

**Purpose:** check authorization for the exact ServiceAccount identity.

```bash
kubectl --context kind-kind auth can-i list secrets \
  --as=system:serviceaccount:todoapp:secrets-reader -n todoapp
```

**Expected:** `yes`. `no` indicates missing or incorrect permissions/binding. An impersonation error means the host user's credentials cannot run this check; it does not establish that the ServiceAccount lacks access. The actual in-container request below remains necessary.

## List Secrets from the Deployment Container

**Purpose:** open a shell in a running application container.

```bash
kubectl --context kind-kind exec -it -n todoapp deployment/todoapp -c todoapp -- sh
```

| Argument | Meaning |
| --- | --- |
| `--context kind-kind` | Select this project's kind cluster |
| `exec` | Execute a command inside a running container |
| `-i` | Keep standard input open for typing commands |
| `-t` | Allocate a terminal; `-it` combines both flags |
| `-n todoapp` | Select namespace `todoapp` |
| `deployment/todoapp` | Select a Pod belonging to Deployment `todoapp` |
| `-c todoapp` | Select the container named `todoapp`, from `containers[].name` |
| `-- sh` | Separate kubectl arguments from the command and start a shell |

**Expected:** an interactive shell opens. If no running Pod is available, resolve the readiness failure first. The selected Pod must use `secrets-reader`; `exec` itself does not change its ServiceAccount.

Run the following **inside the container**. It preserves the theory's ServiceAccount variables and curl request. The response is filtered before display so neither Secret values nor annotations containing copies of them appear in terminal output or screenshots.

```sh
SERVICEACCOUNT=/var/run/secrets/kubernetes.io/serviceaccount
APISERVER=https://kubernetes.default.svc
TOKEN=$(cat "${SERVICEACCOUNT}/token")
CACERT=${SERVICEACCOUNT}/ca.crt

curl --fail --silent --show-error --cacert "${CACERT}" \
  --header "Authorization: Bearer ${TOKEN}" \
  -X GET "${APISERVER}/api/v1/namespaces/todoapp/secrets" |
  python -c '
import json
import sys
result = json.load(sys.stdin)
print("kind:", result["kind"])
for item in result["items"]:
    print(item["metadata"]["namespace"] + "/" + item["metadata"]["name"])
'
```

The token authenticates the Pod's ServiceAccount. `ca.crt` verifies the API server certificate. The URL addresses the Secret collection in `todoapp`, not Pods and not the `mysql` namespace. Do not print `TOKEN` or enable shell tracing.

**Expected output** includes:

```text
kind: SecretList
todoapp/app-secret
```

Additional Secret names may appear if the namespace contains other Secrets. This confirms the API request succeeds using credentials mounted inside the application container.

**If different:** HTTP `403` indicates insufficient authorization; `401` indicates an authentication problem. Missing token/CA files indicate a ServiceAccount mount issue. DNS or connection errors indicate API connectivity problems. `curl: not found` or `python: not found` means the selected image lacks a required tool. If curl fails, the Python filter may also report that no JSON response was available.

Return to the host shell when finished:

```sh
unset TOKEN
exit
```

## Verification Evidence

The learner reported running the project and provided terminal output from `kubectl exec -it todoapp-6f8f99b74f-q95tb -- sh`. The request from that container returned a `v1` `SecretList` containing Secret `app-secret` in `todoapp`. The following is a sanitized selection of the supplied response, not a new command execution or a complete API response:

```json
{
  "kind": "SecretList",
  "apiVersion": "v1",
  "items": [
    {
      "metadata": {
        "name": "app-secret",
        "namespace": "todoapp"
      }
    }
  ]
}
```

Secret values, annotations, and other unrelated fields are omitted. The supplied shell transcript contains prompt/wrapping artifacts; use the clean command above when repeating the check. The original exec command omitted `-n`, relying on the current namespace; this guide explicitly selects `todoapp`.

No observed node or workload readiness output for the current configuration was supplied in this chat. Those checks remain expected results to verify, rather than recorded successes. The provided API response demonstrates successful listing at the time of the learner's check; it does not independently establish the current Pod identity or readiness of all workloads.

Files `screenshot-1.png` and `screenshot-2.png` are present. Their contents were not inspected while preparing this guide. Attach evidence of the successful in-container request to the PR, using a filtered or redacted screenshot with no token, Secret values, or sensitive annotations.

## Submit

Include `security/rbac.yml`, the relevant configuration/script changes, and this `INSTRUCTION.md` in the PR from your fork. Ensure the committed `bootstrap.sh` includes applying RBAC before the application Deployment. Attach the required screenshot of the successful API request, then submit the PR URL on the learning platform.

Fork ownership, PR attachments, and platform submission are separate README requirements and were not verified during document preparation. No deployment, restart, or live-cluster checks were executed while writing this file.
