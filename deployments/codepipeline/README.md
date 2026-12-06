# nginx-s3-gateway CI/CD (CodePipeline)

```
GitHub (staging) ─► staging-nginx-s3-gateway-pipeline
                     Build: staging-nginx-s3-gateway-build ─► ECR :staging-<sha>, :staging
                     Deploy: staging host (ec2-nginx-s3-gateway-testing-group)

GitHub (master)  ─► PROD-NGINX-S3-GATEWAY-PIPELINE
                     Build: PROD-NGINX-S3-GATEWAY-BUILD ─► ECR :prod-<sha>, :prod
                     Approval (manual)
                     Deploy: prod hosts (ec2-nginx-s3-gateway-prod-group), one at a time,
                             each taken out of ALB target group proxy-static-target-prod
```

The repo files that drive it are [buildspec.yml](../../buildspec.yml),
[appspec.yml](../../appspec.yml) and [deploy/hooks/](../../deploy/hooks/).

On each host, the hooks:
- pull the exact image that was built (`<env>-<sha>`);
- write `/etc/nginx-s3-gateway/<env>.env` (mode 600) from the secret `nginx-s3-gateway/<env>`;
- stop the container that publishes port 80 and keep it as `s3-gateway-prev`;
- start `s3-gateway`, then check `/health`;
- if the health check fails, restore `s3-gateway-prev` and fail the deployment.

## One-time setup

### 1. Settings secrets (one per environment)

Each secret is a JSON object holding the container's environment variables: `S3_BUCKET_NAME`, `S3_ACCESS_KEY_ID`,
`S3_SECRET_KEY`, `S3_SERVER`, `S3_SERVER_PORT`, `S3_SERVER_PROTO`, `S3_REGION`, `S3_STYLE`,
`AWS_SIGS_VERSION`, `ALLOW_DIRECTORY_LIST`, `PROXY_CACHE_VALID_*`.

To copy the settings from a running container (run this on the host):

```bash
sudo docker inspect <container> --format '{{range .Config.Env}}{{println .}}{{end}}' \
  | grep -E '^(S3_|AWS_SIGS_VERSION|ALLOW_|PROVIDE_|APPEND_|PROXY_CACHE)' \
  | jq -R 'split("=") | {(.[0]): (.[1:] | join("="))}' | jq -s add > /tmp/s3gw.json
aws secretsmanager create-secret --region us-east-1 --name nginx-s3-gateway/staging \
  --secret-string file:///tmp/s3gw.json && shred -u /tmp/s3gw.json
```

Repeat this with `nginx-s3-gateway/prod`, using the settings of a prod gateway container.

### 2. Tag the deployment targets

```bash
aws ec2 create-tags --region us-east-1 --resources i-0079a356b4b002fa7 \
  --tags Key=ec2-nginx-s3-gateway-testing-group,Value=
aws ec2 create-tags --region us-east-1 \
  --resources i-0f26f2041384689ee i-0702bac17ede2a78d i-006513264d0123df3 \
  --tags Key=ec2-nginx-s3-gateway-prod-group,Value=
```

### 3. GitHub connection

The CodeStar connection (the `GitHubConnectionArn` parameter) must be able to access
`TaksoAi/taksoai-nginx-s3-gateway`. To grant it, go to GitHub, then Settings, Applications, AWS Connector for GitHub, Repository access.

### 4. Create the stack

```bash
aws cloudformation deploy --region us-east-1 \
  --stack-name nginx-s3-gateway-pipeline \
  --template-file deployments/codepipeline/pipeline.yaml \
  --capabilities CAPABILITY_NAMED_IAM
```

CodePipeline starts each pipeline once when it is created:
- **Staging** builds the `staging` branch. That branch needs `buildspec.yml` (merge this work into it first); otherwise the Build stage fails and nothing is deployed.
- **Prod** builds `master` and stops at the manual approval, so nothing is deployed until someone approves.

## Rollback

- **Automatic:** if a new container fails its health check, it is replaced by the previous one and the deployment fails.
- **Manual, on a host:** `sudo docker rm -f s3-gateway && sudo docker rename s3-gateway-prev s3-gateway && sudo docker start s3-gateway`
- **Through the pipeline:** in CodePipeline, select "Retry"/"Release change" on an older execution, or redeploy an older revision in CodeDeploy.
