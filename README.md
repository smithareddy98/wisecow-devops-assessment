# Wisecow Container and Kubernetes Deployment

This repository contains the Wisecow application packaged in a Docker image and the Kubernetes files used to run it. It also includes two monitoring scripts for the DevOps assessment.

## Repository structure

| Path | What it is used for |
|---|---|
| `wisecow.sh` | Wisecow application startup script |
| `Dockerfile` | Builds the application image and runs it as a non-root user |
| `k8s/deployment.yaml` | Runs two application pods |
| `k8s/service.yaml` | Gives the pods a stable in-cluster address |
| `k8s/ingress.yaml` | Routes browser traffic to the service and enables HTTPS |
| `k8s/cluster-issuer.yaml` | Configures a self-signed certificate issuer for a local test cluster |
| `k8s/kustomization.yaml` | Keeps the Kubernetes resources together and allows the image to be changed |
| `.github/workflows/ci-cd.yaml` | Builds and pushes the image; deploys when cluster credentials are configured |
| `scripts/` | Contains the system health monitor and application health checker |

## 1. Build and run with Docker

Run these commands from the repository root:

```bash
docker build -t wisecow:local .
docker run --rm -p 4499:4499 wisecow:local
```

Open `http://localhost:4499` in a browser. Stop the container with `Ctrl+C`.

The image uses Debian slim because the application needs the `fortune`, `cowsay` and `nc` commands. The container runs as the unprivileged `wisecow` user rather than root.

## 2. Kubernetes deployment

The manifests are configured for this repository image:

`ghcr.io/smithareddy98/wisecow-devops-assessment:latest`

The GitHub Actions workflow builds and publishes the image to this same GHCR path automatically from the GitHub repository name.

The following example is for a local `kind` cluster. Install `kind`, `kubectl` and Docker first, and create a cluster. For Minikube, enable its ingress add-on instead of installing the kind ingress controller.

```bash
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/latest/download/cert-manager.yaml
kubectl wait --for=condition=Established crd/clusterissuers.cert-manager.io --timeout=120s
kubectl apply -f https://kind.sigs.k8s.io/examples/ingress/deploy-ingress-nginx.yaml
kubectl -n cert-manager rollout status deployment/cert-manager-webhook --timeout=120s
kubectl apply -f k8s/cluster-issuer.yaml
kubectl apply -k k8s/
kubectl rollout status deployment/wisecow --timeout=120s
```

For a local test, point `wisecow.local` to the address of your ingress controller. On a typical local kind setup, add this entry to your machine's hosts file:

```text
127.0.0.1 wisecow.local
```

Then check the application over HTTPS:

```bash
curl -k https://wisecow.local/
kubectl get certificate wisecow-tls
```

The certificate is self-signed, so `curl -k` is used only for this local test. For a public deployment, use a real domain and configure a trusted issuer such as Let's Encrypt.

If you only want to check the service without Ingress, use a port-forward in one terminal:

```bash
kubectl port-forward service/wisecow 8080:80
```

Then open `http://localhost:8080` in another terminal or run `curl http://localhost:8080`.

## 3. GitHub Actions pipeline

The workflow runs on pushes to `main` and can also be started manually from the Actions tab. It builds the Docker image and pushes two tags to GitHub Container Registry (GHCR): the short commit SHA and `latest`.

The deployment job needs a Kubernetes cluster that the GitHub-hosted runner can reach. Add a repository secret named `KUBE_CONFIG` containing the base64-encoded kubeconfig for that cluster. A cluster running only on your laptop is not reachable from GitHub-hosted runners.

If `KUBE_CONFIG` is not set, the workflow skips the Kubernetes deployment steps; the image build and push job can still run. In the latest verified workflow run, the image build and push succeeded, while the deployment steps were skipped because `KUBE_CONFIG` was not configured.

Make the repository public if that is required by the assessment instructions. If the GHCR package is private, configure an image pull secret in the Kubernetes namespace before deploying.

## 4. TLS setup

TLS is configured at the Ingress. cert-manager requests a certificate from the `selfsigned-issuer` and stores it in the `wisecow-tls` secret. This is suitable for demonstrating the TLS configuration on a local cluster, but browsers will not automatically trust a self-signed certificate.

## 5. Monitoring scripts

### Cross-platform system health monitor (Linux and Windows)

The Bash script checks CPU usage, memory usage, disk usage and running process count on Linux and Windows. On Linux, it uses native system utilities. On Windows, it uses PowerShell through Git Bash. It prints results, writes them to a log file, and exits with status `1` if a threshold is exceeded or `0` if all checks pass.

**Linux:**

```bash
chmod +x scripts/system_health_monitor.sh
./scripts/system_health_monitor.sh -c 80 -m 80 -d 80 -p 300 -l health.log
./scripts/system_health_monitor.sh -h
```

**Windows (PowerShell with Git Bash installed):**

```powershell
& "C:\Program Files\Git\bin\bash.exe" scripts/system_health_monitor.sh
```

### Application health checker

The Python script checks one or more HTTP or HTTPS URLs. It supports a request timeout, retries and an option to skip certificate verification for local self-signed certificates.

**Linux/macOS:**

```bash
python3 scripts/app_health_checker.py https://example.com
python3 scripts/app_health_checker.py -t 5 -r 2 http://localhost:4499
python3 scripts/app_health_checker.py -k https://wisecow.local
```

**Windows:**

```powershell
python scripts/app_health_checker.py -t 5 -r 1 http://localhost:4499
```

If the `python` command is not recognized on Windows, run the script using the full path to your installed Python executable.

The application health checker exits with status `0` when all URLs respond with a successful or redirect status, and `1` if any URL is unavailable or returns an HTTP error status.

## Source acknowledgement

The Wisecow application script is based on the upstream project by nyrahul: https://github.com/nyrahul/wisecow. The Docker, Kubernetes, CI/CD and monitoring-script files in this assessment repository are the deployment and supporting work for this submission.
