# FormFlow ⚡

A 3-tier containerized web application demonstrating an end-to-end DevOps delivery pipeline—from **Terraform-provisioned AWS infrastructure** to **Docker Compose orchestration** and **automated GitHub Actions CI/CD** with semantic versioning (`v*`), live `/version` verification, and one-click rollbacks.

## What It Does

- **Submission Form (`/`)**: Visitors submit their name, email, and message at `http://44.198.144.136`.
- **PostgreSQL Persistence**: Submissions are stored in a `postgres:15-alpine` container backed by a persistent Docker volume (`postgres_data`).
- **Live Submissions View (`/submissions`)**: Lists all saved submissions from the database.
- **Health & Version Endpoints (`/health`, `/version`)**: Exposes service health and the currently deployed release tag or commit SHA.

---

## Architecture Overview

```
             [ Developer runs ./push.sh (main + v* tag) ]
                                  │
                                  ▼
                    [ GitHub Actions Pipeline ]
                  (Build & Push to Docker Hub)
                                  │
         DEPLOY_HOST (Terraform)  │  SSH (ubuntu) + Docker Compose
         & DEPLOY_SSH_KEY         │  + /version verification
                                  ▼
           ┌────────────────────────────────────────────┐
           │              AWS EC2 (Ubuntu 22.04)        │
           │     VPC + Public Subnet + Security Group   │
           │                                            │
           │   ┌────────────────────────────────────┐   │
           │   │           Docker Compose           │   │
           │   │                                    │   │
           │   │  frontend (nginx:alpine, :80)      │   │
           │   │   ├── / & /submissions (static UI) │   │
           │   │   └── /api, /health, /version ──┐  │   │
           │   │                                 ▼  │   │
           │   │  backend (node:24-alpine, :5000)   │   │
           │   │   └── Express API + migrations  │  │   │
           │   │                                 ▼  │   │
           │   │  postgres (postgres:15-alpine,5432)│   │
           │   │   └── volume: postgres_data        │   │
           │   └────────────────────────────────────┘   │
           └────────────────────────────────────────────┘
```

---

## Project Structure

```
cloud-capstone-project/
├── .github/
│   └── workflows/
│       └── deploy.yml              # CI/CD build, deploy, /version check & rollback
├── application/
│   ├── backend/
│   │   ├── __tests__/              # Backend API tests
│   │   ├── db.js                   # PostgreSQL connection pool & migrations
│   │   ├── server.js               # Express API (/api/*, /health, /version)
│   │   ├── package.json
│   │   └── Dockerfile              # Backend image (node:24-alpine + GIT_SHA)
│   ├── frontend/
│   │   ├── index.html              # Submission form
│   │   ├── submissions.html        # Submissions list page
│   │   ├── styles.css              # Styling
│   │   ├── nginx.conf              # Nginx reverse proxy (/api, /health, /version)
│   │   └── Dockerfile              # Frontend image (nginx:alpine)
│   └── docker-compose.yml          # Multi-container orchestration
├── terraform-infrastructure/
│   ├── provider.tf                 # AWS & GitHub providers + DEPLOY_HOST secret
│   ├── main.tf                     # VPC, Subnet, IGW, SG, Key Pair, EC2 & EIP
│   ├── variables.tf                # Region, instance type, SSH key & CIDR vars
│   └── output.tf                   # Elastic IP and SSH command outputs
├── push.sh                         # Automated commit, SemVer tag & push script
└── .gitignore                      # Protects tfstate, tfvars, .env, keys & node_modules
```

---

## Running Locally

### 1. With Docker Compose (Recommended)

Create a `.env` file inside `application/` (or export `IMAGE_TAG`, `DB_PASSWORD`, and `DOCKERHUB_USERNAME`), then build and start the stack:

```bash
cd application
docker compose up -d --build
```

Once started, visit:
- Form: `http://localhost/`
- Submissions: `http://localhost/submissions`
- Health check: `http://localhost/health`
- Version check: `http://localhost/version`

### 2. Backend Only (Without Docker)

Ensure a PostgreSQL instance is running and configured, then start the Node.js API:

```bash
cd application/backend
npm install
npm start
```

The backend listens on `http://localhost:5000`.

---

## Deploying Infrastructure (AWS + Terraform)

1. Authenticate with AWS and export temporary credentials + your GitHub PAT (with `Secrets: Read and write` on this repository):

   ```bash
   aws login
   eval "$(aws configure export-credentials --format env)"
   export GITHUB_TOKEN="your_github_pat"
   ```

2. Configure `terraform-infrastructure/terraform.tfvars` with your SSH public key path:

   ```hcl
   admin_public_key_path = "/home/your-user/.ssh/id_ed25519.pub"
   ```

3. Initialize and apply Terraform:

   ```bash
   cd terraform-infrastructure
   terraform init
   terraform plan
   terraform apply
   ```

Terraform provisions the AWS VPC, subnet, internet gateway, security group, EC2 key pair, Ubuntu 22.04 EC2 instance (with Docker & Docker Compose installed via `cloud-init`), and Elastic IP, and automatically syncs the Elastic IP into the `DEPLOY_HOST` GitHub Actions secret.

---

## Releasing & Rollbacks (CI/CD)

### Automated Release with `push.sh`

Use `./push.sh` to stage changes, commit, validate a `vMAJOR.MINOR.PATCH` tag, and push both the branch and tag to trigger deployment:

```bash
./push.sh
# Commit message: Release v1.2.0
# Version tag (for example v2.3.5): v1.2.0
```

GitHub Actions will:
1. Build and push `formflow-backend` and `formflow-frontend` to Docker Hub tagged with `:v1.2.0` and `:<sha>`.
2. SSH into `ubuntu@$DEPLOY_HOST`, update `~/formflow/.env`, and run `docker compose pull && docker compose up -d --remove-orphans`.
3. Poll `http://$DEPLOY_HOST/version` until the live container reports `{"version":"v1.2.0"}`.

### One-Click Rollback

1. Open **GitHub → Actions → Deploy FormFlow → Run workflow**.
2. Enter the target tag (e.g., `v1.1.0`) or full commit SHA in **`image_tag`**.
3. Click **Run workflow** — the `publish` job is skipped (no rebuild) and the EC2 host switches directly to the selected image tag.
