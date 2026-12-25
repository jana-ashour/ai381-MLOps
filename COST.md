# What this deployment would cost per month on AKS

Prices: Azure retail price list (`prices.azure.com`), region West Europe, pay-as-you-go, USD, read on 14 Dec 2026.
One month = 730 hours.

## AKS: two small nodes, a load balancer, monitoring

| Item | Calculation | Per month |
|---|---|---|
| Control plane, Free tier (no uptime SLA) | | $0.00 |
| 2 nodes, `Standard_B2s_v2` (2 vCPU, 8 GiB each) | 2 × $0.096 × 730 h | $140.16 |
| 2 OS disks, 32 GB Premium SSD (P4) | 2 × $5.81 | $11.61 |
| Standard Load Balancer (the Gateway's entry point) | $0.025 × 730 h | $18.25 |
| Static public IPv4 | $0.005 × 730 h | $3.65 |
| Monitoring: the same Prometheus and Grafana, running on the two nodes | | $0.00 |
| **Total** | | **$173.67** |

Why these nodes: on minikube the whole stack used about 4.2 GB with two API pods, and about 1.2 GB of that is the
control plane, which Azure runs. Under load, six API pods may use up to 3 vCPU (6 × 500m) of the 4 we pay for.

What would change the total:

- **Production uptime SLA** (Standard tier): $0.10 × 730 h = **+$73.00**.
- **Smaller nodes** (`Standard_B2als_v2`, 4 GiB): $63.07 instead of $140.16, total **$96.59**, but memory gets tight at six pods.
- **Azure Managed Prometheus** instead of our own: $0.16 per 10 million samples. Our Prometheus stores about 1,860 samples a
  second, 4.9 billion a month, so **+$78**. Only 1% of that is the churn API; the rest is the default cluster metrics.
- The price list also has a "FreeTierInfrastructureCost" meter ($0.05/h, since October 2026). The AKS pricing page still says the
  Free tier is free, so it is not counted here. If it applied, it would add $36.50.

## Azure Container Apps, scaled to zero

Each replica: 0.5 vCPU and 1 GiB. Per second: $0.000034 per vCPU and $0.000004 per GiB. The first 180,000 vCPU-seconds, 360,000
GiB-seconds and 2 million requests each month are free. The load balancer and HTTPS are included.

| Usage | Per month |
|---|---|
| One replica, 2 hours a day, zero the rest of the time | **$0.00** (inside the free grant) |
| One replica busy all month | $47.63 |
| Two replicas busy all month (our HPA minimum) | $102.82 |
| Four replicas busy all month | $213.19 |

## When each one wins

Container Apps wins for this service today: traffic is low and comes in bursts, so paying nothing while idle beats paying for two
nodes that mostly wait, and the price is a slow first request after an idle period (a cold start).
AKS wins once about four replicas are busy all month, or when several services share the same nodes, because the nodes cost the same
whether they run one service or ten.
AKS also wins when we need what this lab uses: Argo CD, our own Prometheus rules and the Gateway API; the hidden cost is the time
somebody spends upgrading and watching the cluster.

## Lab 6: the LLM, my laptop next to the cloud size

Measured on 25 Dec 2026 with `python -m llm.benchmark` (8 requests per level, at most 128 tokens each), both served by Ollama.

| Where | Model | Concurrency | TTFT median | TTFT worst | Tokens/s (all requests) | Cost while running | $ per 1M tokens |
|---|---|---|---|---|---|---|---|
| My laptop, RTX 4050 Laptop GPU (6 GB) | `qwen3:4b-instruct` | 1 | 0.05 s | 0.06 s | 22.2 | electricity only | about 0 |
| My laptop, RTX 4050 Laptop GPU (6 GB) | `qwen3:4b-instruct` | 4 | 0.17 s | 0.23 s | 50.6 | electricity only | about 0 |
| Cloud size, 2 vCPU / 4 GiB, CPU only | `qwen2.5:3b` | 1 | 0.59 s | 0.99 s | 1.8 | $0.216 per hour | $32.69 |
| Cloud size, 2 vCPU / 4 GiB, CPU only | `qwen2.5:3b` | 4 | 71.84 s | 73.40 s | 2.7 | $0.216 per hour | $21.82 |

How the cloud-size run was done (Part 2, Option B): the `llm-image` workflow built `ghcr.io/jana-ashour/ai381-mlops-llm:c1a93a0`
and pushed it to GHCR, and I ran that image on my laptop with `--cpus 2 --memory 4g`, the size I would rent.
$0.216 per hour is the lab's price for Azure Container Apps at 2 vCPU and 4 GiB while running.
Cost per million tokens = price per hour ÷ (tokens per second × 3600) × 1,000,000.

- On the laptop, Ollama reports the model as 23% CPU / 77% GPU: with four parallel slots it needs 5.4 GB and does not fit
  completely in 6 GB of GPU memory, so four requests at once give about 2.3 times the throughput, not 4 times.
- At the cloud size the image serves two requests at a time, so at concurrency 4 the other two wait in a queue:
  the median time to first token goes from 0.59 s to about 72 s, while total throughput only rises from 1.8 to 2.7 tokens per second.
- Cold start: the container answered `/v1/models` 6 seconds after `docker run`, and the first answer took another 23 seconds
  while the model loaded into memory. The image was already on my laptop; in the cloud a cold start also has to pull the 12.5 GB
  image. Scale to zero costs nothing while idle, but the first request after an idle period waits for that whole cold start.
- Hosted API instead of our own server: we pay $0.216 for every hour the container is up, however few tokens it produces,
  so $21.82 per million tokens is our best case, with the server busy all the time. A hosted API is cheaper whenever its
  price per million tokens is below that, and by a wide margin at low or bursty traffic. As a reference point, a small hosted
  model such as GPT-4o mini was listed at about $0.60 per million output tokens (third-party price trackers, read on
  25 Dec 2026; check the provider's own price page before quoting it). Our own server only wins with steady, high traffic on
  faster hardware than 2 vCPU, or when the questions and documents must not leave our infrastructure.

Token usage and latency are on the Grafana dashboard (`monitoring/dashboard.json`): the panels "LLM tokens per second" and
"LLM request latency p95" read the gateway's `/metrics`, which Prometheus scrapes through `monitoring/values-llm.yaml`.
