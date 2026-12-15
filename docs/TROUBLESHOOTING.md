# Engineering & Troubleshooting Log

Real-world issues encountered and resolved while building this multi-cluster lab on Windows + Docker Desktop (WSL2):

## 1. Cross-Cluster Routing on Docker Desktop (WSL2)
* **Symptom:** Running rgocd cluster add from the Windows host failed with either 
o such host (for prod-cluster-control-plane) or a TCP timeout on the container bridge IP (172.18.0.3:6443).
* **Root Cause:** On Windows, Docker Desktop runs containers inside a virtualized Linux network namespace. The Windows host cannot route directly to internal Docker bridge IPs (172.18.0.0/16), whereas Kind containers on the shared kind bridge network can communicate directly over those internal IPs.
* **Resolution:** Inspected prod-cluster-control-plane to extract its Docker bridge IP and created a declarative ArgoCD cluster Secret directly on hub-cluster using kubectl.

## 2. YAML Unmarshaling & Line-Ending Hygiene
* **Symptom:** ArgoCD reported ComparisonError: error converting YAML to JSON: did not find expected key.
* **Root Cause:** Indentation loss on sequence items (- name: nginx) during terminal copy-paste.
* **Resolution:** Standardized manifest generation using UTF-8 encoding without BOM and verified manifest parsing with rgocd app get --hard-refresh.