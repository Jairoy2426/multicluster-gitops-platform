# Architecture & Design Decisions

## 1. Hub-and-Spoke Isolation
Running ArgoCD inside a dedicated **Hub Cluster** (hub-cluster) separates the deployment control plane from application workloads in the **Spoke Cluster** (prod-cluster):
* **Blast Radius Containment:** Workload resource spikes or namespace misconfigurations in prod-cluster cannot starve ArgoCD controllers.
* **Centralized RBAC & Auditability:** Cluster credentials and sync policies are managed centrally in the rgocd namespace on the hub.
* **Horizontal Scalability:** Onboarding additional environments (e.g., staging, dr) requires only adding a labeled cluster secret—zero changes to application manifests.

## 2. Declarative Cluster Registration
Rather than relying on imperative rgocd cluster add commands from a developer workstation, spoke clusters are registered declaratively:
1. A dedicated rgocd-manager ServiceAccount and ClusterRoleBinding are provisioned in kube-system on the target cluster.
2. A long-lived kubernetes.io/service-account-token Secret extracts the bearer token and cluster CA certificate.
3. A Kubernetes Secret labeled rgocd.argoproj.io/secret-type: cluster and env: production is applied to hub-cluster, allowing the ApplicationSet controller to discover the cluster automatically.

## 3. Sync Policy & Drift Prevention
The ApplicationSet enforces three core GitOps guardrails:
* utomated.prune: true — Removes orphaned Kubernetes resources if their manifests are deleted from Git.
* utomated.selfHeal: true — Reverts manual kubectl edit or kubectl scale drift on target clusters back to the declared Git revision.
* CreateNamespace=true — Ensures target workload namespaces are provisioned idempotently during initial sync.