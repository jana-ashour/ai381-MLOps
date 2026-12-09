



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


