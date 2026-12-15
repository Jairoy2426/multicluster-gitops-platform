# Multi-Cluster GitOps Delivery Platform (ArgoCD + Kubernetes)

![Kubernetes](https://img.shields.io/badge/Kubernetes-v1.37-326CE5?style=for-the-badge&logo=kubernetes&logoColor=white)
![ArgoCD](https://img.shields.io/badge/ArgoCD-GitOps-EF7B4D?style=for-the-badge&logo=argo&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Kind_Clusters-2496ED?style=for-the-badge&logo=docker&logoColor=white)
![PowerShell](https://img.shields.io/badge/Automation-PowerShell-5391FE?style=for-the-badge&logo=powershell&logoColor=white)

A deterministic **Hub-and-Spoke GitOps delivery platform** built with **Kubernetes (Kind)** and **ArgoCD**. Instead of imperative push-based CI scripts with broad cluster credentials, this repository acts as the single source of truth - dynamically discovering target clusters by label, enforcing desired state, and automatically remediating configuration drift.

---

## 1. System Topology (Hub-and-Spoke Architecture)

```mermaid
flowchart LR
    Git[("GitHub Repository<br/>(main branch)")] -->|Polls & Reconciles| ArgoCD

    subgraph HubCluster["Hub Cluster (kind-hub-cluster)"]
        ArgoCD["ArgoCD Control Plane"]
        AppSet["ApplicationSet<br/>(Selector: env=production)"]
        Secret[("Declarative Cluster Secret<br/>(prod-cluster-secret)")]
        AppSet --> ArgoCD
        Secret --> ArgoCD
    end

    subgraph ProdCluster["Prod Workload Cluster (kind-prod-cluster)"]
        SA["ServiceAccount:<br/>argocd-manager"]
        Deploy["Deployment:<br/>web-frontend (2 Replicas)"]
        Svc["Service:<br/>web-frontend (ClusterIP :80)"]
        Deploy --> Svc
    end

    ArgoCD ==>|"HTTPS :6443<br/>(Docker Bridge Network)"| SA
    SA -.->|Reconciles State| Deploy

    style HubCluster fill:#0d1117,stroke:#58a6ff,stroke-width:2px,color:#c9d1d9
    style ProdCluster fill:#0d1117,stroke:#3fb950,stroke-width:2px,color:#c9d1d9
    style ArgoCD fill:#1f6feb,stroke:#58a6ff,color:#ffffff
    style Deploy fill:#238636,stroke:#3fb950,color:#ffffff
```

---

## 2. GitOps Reconciliation & Self-Healing Sequence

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

    Note over Prod: Out-of-band drift simulated<br/>(kubectl scale --replicas=1)
    Hub->>Prod: Detect state deviation
    Hub->>Prod: Self-Heal: Restore replicas=2
```

---

## 3. Live Execution Proof (Captured from Cluster Run)

### Multi-Cluster Application Sync (rgocd app list)
ArgoCD's ApplicationSet Cluster Generator automatically discovered prod-cluster ([https://172.18.0.3:6443](https://172.18.0.3:6443)) via its env=production label and reconciled the workload:

```text
NAME                              CLUSTER                  NAMESPACE  PROJECT  STATUS  HEALTH   SYNCPOLICY  REPO                                                        PATH             TARGET
argocd/prod-cluster-web-frontend  [https://172.18.0.3:6443](https://172.18.0.3:6443)  demo-app   default  Synced  Healthy  Auto-Prune  [https://github.com/Jairoy2426/multicluster-gitops-demo.git](https://github.com/Jairoy2426/multicluster-gitops-demo.git)  apps/nginx-demo  main
```

### Workload Verification on Spoke Cluster (prod-cluster)
```text
PS> kubectl --context kind-prod-cluster get all -n demo-app
NAME                                READY   STATUS    RESTARTS   AGE
pod/web-frontend-84d69f5f4c-77mwp   1/1     Running   0          10s
pod/web-frontend-84d69f5f4c-9qx95   1/1     Running   0          10s

NAME                   TYPE        CLUSTER-IP     EXTERNAL-IP   PORT(S)   AGE
service/web-frontend   ClusterIP   10.96.156.59   <none>        80/TCP    10s

NAME                           READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/web-frontend   2/2     2            2           10s
```

### Automated Drift Remediation (selfHeal: true)
When web-frontend was manually scaled down to 1 replica directly on prod-cluster, ArgoCD detected the drift and restored the second pod within **1 second**:

```text
PS> kubectl --context kind-prod-cluster scale deployment web-frontend --replicas=1 -n demo-app
deployment.apps/web-frontend scaled

PS> kubectl --context kind-prod-cluster get pods -n demo-app -w
NAME                            READY   STATUS    RESTARTS   AGE
web-frontend-84d69f5f4c-9qx95   1/1     Running   0          43s
web-frontend-84d69f5f4c-bfjfl   1/1     Running   0          1s
```

---

## 4. Key Engineering Decisions

| Component | Design Choice | Production Benefit |
| :--- | :--- | :--- |
| **Control Plane Isolation** | Dedicated hub-cluster for ArgoCD | Separates deployment orchestration from workload blast radius |
| **Cluster Onboarding** | Declarative Kubernetes Secret (env=production) | Eliminates imperative CLI state and enables label-based auto-discovery |
| **Network Routing** | Direct Docker Bridge IP (172.18.0.3:6443) | Solves WSL2/Docker Desktop host-to-container subnet isolation |
| **Drift Guardrails** | selfHeal: true + prune: true | Prevents configuration drift and cleans up orphaned resources automatically |

---

## 5. Repository Structure

```text
├── README.md                     # Visual architecture, Mermaid diagrams & live execution logs
├── apps/
│   └── nginx-demo/
│       ├── deployment.yaml       # Stateless NGINX workload with CPU/Memory bounds
│       └── service.yaml          # Internal ClusterIP service
├── argocd/
│   └── applicationset.yaml       # Multi-cluster ApplicationSet (env=production)
├── scripts/
│   ├── bootstrap-clusters.ps1    # End-to-end cluster & ArgoCD setup automation
│   └── cleanup.ps1               # Local cluster teardown script
└── docs/
    ├── ARCHITECTURE.md           # Control plane vs. workload plane design decisions
    └── TROUBLESHOOTING.md        # Engineering notes on Docker WSL2 bridge networking
```

---

## 6. Quick Start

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