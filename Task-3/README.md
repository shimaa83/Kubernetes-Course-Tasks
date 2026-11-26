
# Task Session 3 & 4: MySQL Read Replicas, RBAC, NetworkPolicy & Helm


## 1. Project Overview

In this task, I upgraded the application from Task 2.

The main goal was to split MySQL into two services:

- **mysql-write:** Handles all write operations.
- **mysql-read:** Handles read operations using two replicas.

The read replicas copy data from the write server using MySQL replication.

I also created a new Kubernetes user, configured RBAC permissions, added a NetworkPolicy, and packaged the application using Helm.

## 2. Architecture

![Task 3 Architecture](images/architecture.png)

The application uses two MySQL services:

- `mysql-write` for inserting and updating data.
- `mysql-read` for reading data.

Both MySQL services use the same Persistent Volume, but each server has its own data directory.

The NetworkPolicy allows MySQL traffic only from the application Pods and other MySQL Pods.

## 3. Technologies Used

- Docker
- Kubernetes
- Minikube
- kubectl
- Helm 3
- MySQL 8.4
- FastAPI
- RBAC
- NetworkPolicy
- Persistent Volumes and Persistent Volume Claims
- MySQL Replication

## 4. Project Structure

```text
Task-3/
│
├── README.md
├── images/
│   └── architecture.png
│
├── screenshots/
│   ├── 1.png
│   ├── 2.png
│   ├── ...
│   └── 12.png
│
├── certs/
├── k8s/
│   ├── configmap.yaml
│   ├── dev-user-csr.yaml
│   ├── ingress.yaml
│   ├── mysql-read.yaml
│   ├── mysql-write.yaml
│   ├── network-policy.yaml
│   ├── rbac.yaml
│   ├── secret.yaml
│   ├── storage.yaml
│   └── webapp.yaml
│
├── mysql/
│   ├── Dockerfile
│   ├── conf/
│   ├── initdb/
│   └── schema/
│
├── webapp/
│   ├── Dockerfile
│   ├── app/
│   └── requirements.txt
│
└── webapp-stack/
    ├── Chart.yaml
    ├── values.yaml
    └── templates/
```

## 5. Implementation Steps

### Step 1: Prepare the Cluster

- Started the Minikube cluster with three nodes.
- Checked that all nodes were Ready.
- Checked that Calico was running.
- Removed the old Task 2 workloads and MySQL data.
- Kept the `webapp-stack` namespace.

### Step 2: Build Docker Images

Built the new application and MySQL images:

```bash
docker build -t webapp-api:task3 ./webapp
docker build -t webapp-mysql:task3 ./mysql
```

Loaded both images into Minikube.

### Step 3: Create a Kubernetes User

Created a new user:

- Username: `dev-user`
- Group: `webapp-devs`

Generated a client certificate and configured the Kubernetes CertificateSigningRequest.

### Step 4: Configure RBAC

Created:

- Role: `webapp-developer`
- RoleBinding: `webapp-developer-binding`
- ClusterRole: `pv-manager`
- ClusterRoleBinding: `pv-manager-binding`

The user can manage the required resources inside `webapp-stack` and manage Persistent Volumes.

The user cannot access cluster resources such as Nodes.

### Step 5: Configure Storage and Application Settings

Created:

- Secret: `mysql-secret`
- ConfigMap: `webapp-config`
- Persistent Volume: `mysql-pv`
- Persistent Volume Claim: `mysql-pvc`

The ConfigMap contains:

```text
MYSQL_WRITE_HOST=mysql-write
MYSQL_READ_HOST=mysql-read
```

### Step 6: Deploy MySQL Write and Read Servers

Created two MySQL Deployments:

**mysql-write**
- 1 replica.
- Uses `MYSQL_ROLE=source`.
- Handles write operations.

**mysql-read**
- 2 replicas.
- Uses `MYSQL_ROLE=replica`.
- Copies data from `mysql-write`.
- Uses a separate data directory for each replica.
- Runs in read-only mode.

### Step 7: Update the Application

Updated the application image to:

```text
webapp-api:task3
```

The application sends write requests to `mysql-write` and read requests to `mysql-read`.

### Step 8: Configure NetworkPolicy

Created:

```text
mysql-allow-app
```

It allows MySQL traffic on TCP port `3306` only from:

- Application Pods.
- MySQL Pods for replication.

### Step 9: Create the Helm Chart

Created the Helm chart:

```text
webapp-stack
```

The chart includes:

- Secret and ConfigMap.
- Persistent Volume and Persistent Volume Claim.
- MySQL write and read Deployments.
- Application Deployment and Service.
- NetworkPolicy.
- Ingress.

The main settings are stored in `values.yaml`.

### Step 10: Install the Application with Helm

Installed the chart as `dev-user`:

```bash
helm install webapp ./webapp-stack -n webapp-stack
```

Checked the release:

```bash
helm list -n webapp-stack
helm status webapp -n webapp-stack
```

## 6. Verification and Results

The following checks were completed successfully.

| Test | Expected Result | Status |
|---|---|---|
| User identity | `dev-user` | Passed |
| RBAC inside namespace | Allowed | Passed |
| Access to Nodes | Forbidden | Passed |
| Helm installation | Release deployed | Passed |
| Application Pods | 2/2 Ready | Passed |
| MySQL write server | 1/1 Ready | Passed |
| MySQL read replicas | 2/2 Ready | Passed |
| MySQL replication | IO and SQL running | Passed |
| Read-only replica | Writes rejected | Passed |
| Application configuration | Separate read/write hosts | Passed |
| Application POST request | Data written to mysql-write | Passed |
| Application GET request | Data read from mysql-read | Passed |
| Ingress | Application accessible | Passed |
| Helm Upgrade | Replicas increased to 3 | Passed |
| Helm Rollback | Replicas returned to 2 | Passed |

### MySQL Replication

Verified replication using:

```sql
SHOW REPLICA STATUS\G
```

The result showed:

```text
Replica_IO_Running: Yes
Replica_SQL_Running: Yes
Seconds_Behind_Source: 0
```

### Application Test

Tested the application information endpoint:

```bash
curl http://127.0.0.1:8080/api/info
```

The response confirmed:

```json
{
  "version": "task3",
  "write_host": "mysql-write",
  "read_host": "mysql-read",
  "write_db": {
    "read_only": 0
  },
  "read_db": {
    "read_only": 1
  }
}
```

Also tested POST and GET requests.

The POST request wrote data to `mysql-write`, and the GET request returned the data from `mysql-read`.

### Helm Upgrade and Rollback

Increased the application replicas to three:

```bash
helm upgrade webapp ./webapp-stack \
  -n webapp-stack \
  --set app.replicas=3
```

Verified that the application had `3/3` ready replicas.

Then rolled back to the first release:

```bash
helm rollback webapp 1 -n webapp-stack
```

Verified that the application returned to `2/2` ready replicas.

### Ingress Test

Accessed the application through the NGINX Ingress Controller.

The `/api/info` endpoint returned the correct application version and MySQL connection information.

## 7. Screenshots

Screenshots of the implementation and verification results are available in the `screenshots/` folder.

The architecture diagram is available in `images/architecture.png`.

## 8. Conclusion

In this task, I learned how to:

- Configure MySQL source and read replicas.
- Use MySQL replication.
- Manage Kubernetes users and permissions with RBAC.
- Control network traffic using NetworkPolicy.
- Configure Persistent Volumes and Persistent Volume Claims.
- Package and deploy Kubernetes resources using Helm.
- Perform Helm upgrades and rollbacks.
- Connect an application to separate read and write database services.

**Task 3 was successfully implemented and tested.**
