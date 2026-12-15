# Multi-Cluster GitOps Delivery Platform (ArgoCD + Kubernetes)

A deterministic **Hub-and-Spoke GitOps platform** built with **Kubernetes (Kind)** and **ArgoCD**. Instead of imperative push-based CI scripts, this repository acts as the single source of truth—dynamically discovering target clusters by label, enforcing desired state, and automatically remediating configuration drift.

---

## System Topology

```mermaid
flowchart LR
    Git[(GitHub Repo<br/>main branch)] -->|Polls / Reconciles| ArgoCD

    subgraph HubCluster["Hub Cluster (kind-hub-cluster)"]
        ArgoCD[ArgoCD Control Plane]
        AppSet[ApplicationSet<br/>Selector: env=production]
        Secret[(Cluster Secret<br/>prod-cluster-secret)]
        AppSet --> ArgoCD
        Secret --> ArgoCD
    end

    subgraph ProdCluster["Prod Workload Cluster (kind-prod-cluster)"]
        SA[ServiceAccount:<br/>argocd-manager]
        Deploy[Deployment:<br/>web-frontend (2 Replicas)]
        Svc[Service:<br/>web-frontend (ClusterIP)]
        Deploy --> Svc
    end

    ArgoCD ==>|"HTTPS :6443<br/>(Docker Bridge Network)"| SA
    SA -.->|Reconciles| Deploy
```

---

## GitOps Reconciliation & Self-Healing Flow

```mermaid
sequenceDiagram
    autonumber
    actor Dev as Platform Engineer
    participant GH as GitHub (main)
    participant Hub as Hub Cluster (ArgoCD)
    participant Prod as Prod Cluster (demo-app)

    Dev->>GH: Push manifest updates
    Hub->>GH: Detect commit revision diff
    Hub->>Prod: Sync Deployment & Service
    Prod-->>Hub: Status: Synced & Healthy

    Note over Prod: Out-of-band manual change<br/>(e.g. kubectl scale --replicas=1)
    Hub->>Prod: Detect configuration drift
    Hub->>Prod: Self-Heal: Restore replicas=2
```

---

## Key Engineering Highlights

* **Dynamic Cluster Targeting (ApplicationSet):** Uses ArgoCD's Cluster Generator with label selectors (env=production) to automatically generate and manage Application manifests without hardcoding cluster endpoints.
* **Declarative Cluster Onboarding:** Registers spoke clusters via Kubernetes Secret resources (rgocd.argoproj.io/secret-type: cluster) backed by a scoped ServiceAccount token and CA bundle, avoiding local CLI network coupling.
* **Automated Drift Remediation (selfHeal & prune):** Any manual modification made directly via kubectl on the workload cluster is immediately detected and reverted to match Git state.
* **Reproducible Bootstrap Automation:** Includes PowerShell automation scripts under scripts/ to stand up the multi-cluster environment from scratch.

---

## Repository Structure

```text
├── README.md                     # Architecture overview & visual Mermaid diagrams
├── apps/
│   └── nginx-demo/
│       ├── deployment.yaml       # Stateless NGINX workload with CPU/Memory bounds
│       └── service.yaml          # Internal ClusterIP service
├── argocd/
│   └── applicationset.yaml       # Multi-cluster ApplicationSet (env=production)
├── scripts/
│   ├── bootstrap-clusters.ps1    # End-to-end cluster & ArgoCD setup script
│   └── cleanup.ps1               # Resource teardown script
└── docs/
    ├── ARCHITECTURE.md           # Control plane vs. workload plane design decisions
    └── TROUBLESHOOTING.md        # Engineering notes on Docker WSL2 bridge networking
```

---

## Quick Start

1. **Provision clusters & onboard spoke cluster:**
   ```powershell
   .\scripts\bootstrap-clusters.ps1
   ```
2. **Deploy the ApplicationSet:**
   ```powershell
   kubectl --context kind-hub-cluster apply -f argocd/applicationset.yaml
   ```
3. **Verify workload reconciliation on prod-cluster:**
   ```powershell
   kubectl --context kind-prod-cluster get all -n demo-app
   ```
4. **Tear down local clusters:**
   ```powershell
   .\scripts\cleanup.ps1
   ```