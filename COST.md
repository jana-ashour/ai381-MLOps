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
