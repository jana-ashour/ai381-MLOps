



## Run it
```bash
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt
python -m src.train.train        # trains the model into models/
pytest -q                        # all tests should pass
uvicorn src.app.main:app --port 8000
curl -s localhost:8000/health
docker build -t churn-api:local . && docker run --rm -p 8000:8000 churn-api:local
```


- MLflow in Docker Compose; log params, metrics, a data hash, the signature and the model
- Three candidate models compared per slice, latency and size; `MODEL_SELECTION.md`
- The `@champion` alias and a training workflow with a promotion gate
- Deploying the champion image: to Azure Container Apps with OIDC (optional), or on your own laptop with Docker Compose, with a smoke test either way
- Lineage: image tag → commit SHA → MLflow run ID

## Files that help you (read their comments first)
| File | What it is |
|---|---|
| `docker-compose.mlflow.yml` | The MLflow server. `docker compose -f docker-compose.mlflow.yml up -d --wait`, then open http://localhost:5000 |
| `src/train/train_mlflow.py` | Trains the candidates and logs every run. Your work is marked `TODO` |
| `scripts/promote.py` | The promotion gate. Exit code 1 means a model was blocked. Your thresholds are marked `TODO` |
| `.github/workflows/train.yml` | Runs the training and the gate on every pull request |
| `docker-compose.deploy.yml` and `scripts/smoke_test.sh` | The local deployment and the smoke test (works for Azure too) |
| `.github/workflows/deploy-azure.yml.example` | The Azure option, switched off until you rename it |
| `MODEL_SELECTION.md` | The template for your decision |

## Lab 4: the deployment as code (Terraform, local path)

The Lab 3 champion image now runs from `infra-local/` with Terraform instead of `docker compose`.

| File | What it holds |
|---|---|
| `infra-local/versions.tf` | Terraform 1.9 or newer, the `kreuzwerker/docker` provider, where the state lives |
| `infra-local/variables.tf` | Every input (names, image, tag, ports, memory, health path), with validation |
| `infra-local/main.tf` | A network, the image from GHCR, and the container with a health check, a memory cap and `restart: unless-stopped`. Labels `owner`, `course` and `lab` on everything |
| `infra-local/outputs.tf` | `app_url`, `health_url`, the container name and the exact image tag that runs |
| `infra-local/.terraform.lock.hcl` | The exact provider version and checksums, so CI and my laptop use the same provider |
| `.github/workflows/terraform-local.yml` | On every pull request: `fmt`, `validate`, a Trivy scan and the plan posted as a comment |

```bash
cd infra-local
cp terraform.tfvars.example terraform.tfvars     # not committed
terraform init
terraform fmt -check && terraform validate && terraform plan -out=tfplan
terraform apply tfplan
curl -s "$(terraform output -raw health_url)"
bash ../scripts/smoke_test.sh "$(terraform output -raw app_url)"
```

State is a local file (`terraform.tfstate`), ignored by Git together with `*.tfvars` and plans.

**Drift:** a change made outside Terraform (`docker update --memory 256m ...`, or deleting the container in Docker Desktop) shows up in `terraform plan`, and `terraform apply` puts back what Git says.

**Destroy and rebuild** (`terraform destroy`, then one `terraform apply`, timed until `/health` answers), measured on my laptop on 9 Dec 2026:

| Rebuild | Time |
|---|---|
| Image already on the laptop (`keep_locally = true`) | 9.0 s |
| Cold, image pulled again from GHCR | 38.8 s (33 s of it is the pull) |

## Lab 5: Kubernetes, GitOps and observability

| Path | What it holds |
|---|---|
| `deploy/base/` | What Argo CD keeps in the cluster: Deployment (probes, limits, non-root), Service, HPA, Gateway and HTTPRoute, ServiceMonitor |
| `deploy/platform/gatewayclass.yaml` | Applied once per cluster: the Envoy `GatewayClass`, with a ClusterIP service because minikube has no load balancer |
| `deploy/argocd/application.yaml` | The Argo CD application: this repository, `main`, `deploy/base`, self-heal and prune on |
| `.github/workflows/gitops-bump.yml` | After `ci` publishes an image from `main`, commits its tag to `deploy/base/kustomization.yaml` |
| `monitoring/values.yaml`, `monitoring/dashboard.json` | Prometheus and Grafana settings, and the four-panel dashboard |
| `monitoring/slo-rules.yaml` | The SLO (99% success, p95 under 300 ms) and its two alerts |
| `loadtest/k6.js` | The load test: up to 60 users for 3 minutes |
| `drift/drift_report.py`, `drift/drift_report.html` | The Evidently drift report on shifted requests |
| `COST.md` | The monthly cost on AKS, compared with Container Apps |

```bash
minikube start -p lab5 --driver=docker --cpus=4 --memory=6g --addons=metrics-server && minikube profile lab5
helm upgrade --install eg oci://docker.io/envoyproxy/gateway-helm --version v1.9.2 -n envoy-gateway-system --create-namespace --wait
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack -n monitoring --create-namespace -f monitoring/values.yaml --wait
kubectl create namespace argocd
kubectl apply -n argocd --server-side --force-conflicts -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.5.4/manifests/install.yaml
kubectl apply -f deploy/platform/gatewayclass.yaml
kubectl apply -f deploy/argocd/application.yaml          # Argo CD deploys the rest from main
kubectl apply -f monitoring/slo-rules.yaml               # once the churn namespace exists
kubectl -n monitoring create configmap churn-dashboard --from-file=monitoring/dashboard.json
kubectl -n monitoring label configmap churn-dashboard grafana_dashboard=1
```

**Load test** (through the Gateway, so every pod gets traffic), measured on my laptop on 14 Dec 2026:

```bash
kubectl -n envoy-gateway-system port-forward $(kubectl -n envoy-gateway-system get svc -l gateway.envoyproxy.io/owning-gateway-name=churn-gateway -o name) 8888:80 &
k6 run -e URL=http://localhost:8888 loadtest/k6.js
```

| | Result |
|---|---|
| HPA | 2 to 6 pods, about 90 seconds after the load starts (minikube's metrics-server samples once a minute) |
| Requests per second | about 77 with two pods, about 218 with six |
| Errors | 1 in 23,115 |
| p95 latency | **393 ms: the 300 ms target is missed**, because two pods are saturated until the new ones are ready |

**Rollouts**, measured the same day: 40 requests a second through the Gateway during three rollouts in a row.

| | Failed requests |
|---|---|
| Without `preStop` | 79 of 4,001 (1.97%, enough to break the 99% SLO) |
| With a 5-second `preStop` pause | 0 of 4,001 |
