# Multi-Cluster GitOps Delivery Platform (ArgoCD + Kustomize + Kubernetes)

[![GitOps Manifest Validation](https://github.com/Jairoy2426/multicluster-gitops-platform/actions/workflows/validate.yaml/badge.svg)](https://github.com/Jairoy2426/multicluster-gitops-platform/actions/workflows/validate.yaml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg?style=for-the-badge)](LICENSE)
![Kubernetes](https://img.shields.io/badge/Kubernetes-v1.37-326CE5?style=for-the-badge&logo=kubernetes&logoColor=white)
![ArgoCD](https://img.shields.io/badge/ArgoCD-GitOps-EF7B4D?style=for-the-badge&logo=argo&logoColor=white)
![Kustomize](https://img.shields.io/badge/Kustomize-Multi--Env_Overlays-326CE5?style=for-the-badge&logo=kubernetes&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Kind_Clusters-2496ED?style=for-the-badge&logo=docker&logoColor=white)

A deterministic **Hub-and-Spoke GitOps delivery platform** built with **Kubernetes (Kind)**, **ArgoCD**, and **Kustomize**, guarded by a **GitHub Actions CI schema validation pipeline** (yamllint + kubeconform). Instead of imperative push-based CI scripts with broad cluster credentials, this repository acts as the single source of truth - dynamically discovering target clusters by label, rendering environment-specific overlays (staging vs. prod), and automatically remediating configuration drift.

---

## 1. End-to-End CI/GitOps Topology

```mermaid
flowchart LR
    Dev["Platform Engineer"] -->|git push| CI

    subgraph CI["Shift-Left CI (GitHub Actions)"]
        Lint["yamllint"] --> Schema["kubeconform<br/>(K8s & ArgoCD CRDs)"]
    end

    CI -->|Validated main branch| Git[("GitHub Repository<br/>(base + overlays)")]
    Git -->|Polls & Reconciles| ArgoCD

    subgraph HubCluster["Hub Cluster (kind-hub-cluster)"]
        ArgoCD["ArgoCD Control Plane"]
        AppSet["ApplicationSet<br/>(env in: staging, prod)"]
        Secret[("Declarative Cluster Secrets")]
        AppSet --> ArgoCD
        Secret --> ArgoCD
    end

    subgraph ProdCluster["Prod Cluster (env=prod)"]
        DeployProd["web-frontend<br/>(3 Replicas, 250m CPU)"]
        SvcProd["Service (ClusterIP :80)"]
        DeployProd --> SvcProd
    end

    subgraph StagingCluster["Staging Cluster (env=staging)"]
        DeployStg["web-frontend<br/>(1 Replica, 100m CPU)"]
        SvcStg["Service (ClusterIP :80)"]
        DeployStg --> SvcStg
    end

    ArgoCD ==>|"HTTPS :6443<br/>overlays/prod"| DeployProd
    ArgoCD ==>|"HTTPS :6443<br/>overlays/staging"| DeployStg

    style CI fill:#161b22,stroke:#a371f7,stroke-width:2px,color:#c9d1d9
    style HubCluster fill:#0d1117,stroke:#58a6ff,stroke-width:2px,color:#c9d1d9
    style ProdCluster fill:#0d1117,stroke:#3fb950,stroke-width:2px,color:#c9d1d9
    style StagingCluster fill:#0d1117,stroke:#d29922,stroke-width:2px,color:#c9d1d9
    style ArgoCD fill:#1f6feb,stroke:#58a6ff,color:#ffffff
```

---

## 2. GitOps Reconciliation & Self-Healing Sequence

```mermaid
sequenceDiagram
    autonumber
    actor Dev as Platform Engineer
    participant CI as GitHub Actions (CI)
    participant GH as GitHub (main)
    participant Hub as Hub Cluster (ArgoCD)
    participant Prod as Prod Cluster (web-prod)

    Dev->>GH: Push Kustomize overlay updates
    GH->>CI: Trigger yamllint + kubeconform
    CI-->>GH: Status: Passing (Valid Schemas)
    Hub->>GH: Detect commit revision diff
    Hub->>Prod: Sync rendered Kustomize manifests
    Prod-->>Hub: Status: Synced & Healthy

    Note over Prod: Out-of-band drift simulated<br/>(kubectl scale --replicas=1)
    Hub->>Prod: Detect state deviation
    Hub->>Prod: Self-Heal: Restore desired replicas
```

---

## 3. Live Execution Proof (Captured from Cluster Run)

### Multi-Cluster Application Sync (argocd app list)
ArgoCD's ApplicationSet Cluster Generator automatically discovered prod-cluster ([https://172.18.0.3:6443](https://172.18.0.3:6443)) via its cluster label and reconciled the workload:

```text
NAME                              CLUSTER                  NAMESPACE  PROJECT  STATUS  HEALTH   SYNCPOLICY  REPO                                                        PATH             TARGET
argocd/prod-cluster-web-frontend  [https://172.18.0.3:6443](https://172.18.0.3:6443)  web-prod   default  Synced  Healthy  Auto-Prune  [https://github.com/Jairoy2426/multicluster-gitops-platform.git](https://github.com/Jairoy2426/multicluster-gitops-platform.git)  apps/web-frontend  main
```

### Workload Verification on Spoke Cluster (prod-cluster)
```text
PS> kubectl --context kind-prod-cluster get all -n web-prod
NAME                                READY   STATUS    RESTARTS   AGE
pod/web-frontend-84d69f5f4c-77mwp   1/1     Running   0          10s
pod/web-frontend-84d69f5f4c-9qx95   1/1     Running   0          10s

NAME                   TYPE        CLUSTER-IP     EXTERNAL-IP   PORT(S)   AGE
service/web-frontend   ClusterIP   10.96.156.59   <none>        80/TCP    10s

NAME                           READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/web-frontend   2/2     2            2           10s
```

### Automated Drift Remediation (selfHeal: true)
When web-frontend was manually scaled down to 1 replica directly on prod-cluster, ArgoCD detected the drift and restored the replacement pod within **1 second**:

```text
PS> kubectl --context kind-prod-cluster scale deployment web-frontend --replicas=1 -n web-prod
deployment.apps/web-frontend scaled

PS> kubectl --context kind-prod-cluster get pods -n web-prod -w
NAME                            READY   STATUS    RESTARTS   AGE
web-frontend-84d69f5f4c-9qx95   1/1     Running   0          43s
web-frontend-84d69f5f4c-bfjfl   1/1     Running   0          1s
```

---

## 4. Key Engineering Decisions

| Component | Design Choice | Production Benefit |
| :--- | :--- | :--- |
| **Shift-Left CI Gate** | yamllint + kubeconform in GitHub Actions | Blocks malformed YAML or invalid Kubernetes/ArgoCD CRD schemas before merge |
| **DRY Multi-Env Config** | Kustomize ase/ + overlays/staging & prod | Eliminates manifest duplication while scaling replicas and CPU/RAM per environment |
| **Control Plane Isolation** | Dedicated hub-cluster for ArgoCD | Separates deployment orchestration from workload blast radius |
| **Cluster Onboarding** | Declarative Kubernetes Secret with env labels | Enables label-based auto-discovery without imperative CLI coupling |
| **Network Routing** | Direct Docker Bridge IP (172.18.0.3:6443) | Solves WSL2/Docker Desktop host-to-container subnet isolation |
| **Drift Guardrails** | selfHeal: true + prune: true | Reverts out-of-band manual changes and removes orphaned resources automatically |

---

## 5. Repository Structure

```text
├── .github/
│   └── workflows/
│       └── validate.yaml             # CI pipeline: yamllint + kubeconform CRD validation
├── README.md                         # Visual architecture, Mermaid diagrams & live execution logs
├── apps/
│   └── web-frontend/
│       ├── base/                     # Shared Deployment, Service & Kustomization
│       └── overlays/
│           ├── staging/              # Staging patch (1 replica, staging labels)
│           └── prod/                 # Production patch (3 replicas, 250m CPU / 256Mi RAM)
├── argocd/
│   └── applicationset.yaml           # Multi-cluster ApplicationSet routing staging & prod overlays
├── scripts/
│   ├── bootstrap-clusters.ps1        # End-to-end cluster & ArgoCD setup automation
│   └── cleanup.ps1                   # Local cluster teardown script
└── docs/
    ├── ARCHITECTURE.md               # Control plane vs. workload plane design decisions
    └── TROUBLESHOOTING.md            # Engineering notes on Docker WSL2 bridge networking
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
   kubectl --context kind-prod-cluster get all -n web-prod
   ```
4. **Tear down local clusters:**
   ```powershell
   .\scripts\cleanup.ps1
   ```

---

## 7. License

This project is licensed under the [MIT License](LICENSE).
