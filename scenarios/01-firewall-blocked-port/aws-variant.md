# Mode B Variant: AWS Security Group blocks API port 8000 (Scenario 01)

This is the Mode B (AWS) counterpart to Scenario 01 (`01-firewall-blocked-port`), replacing host-level `iptables` with an AWS VPC Security Group rule.

**Status:** `UNVERIFIED` (authored and ready to run; no AWS credentials were available in the build environment).

## Fault injection

Revoke the port `8000` ingress rule from `edge` SG on `app` SG (`app_sg_id` and `edge_sg_id` from `terraform output`):

```bash
EDGE_SG=$(terraform -chdir=terraform output -raw edge_sg_id)
APP_SG=$(terraform -chdir=terraform output -raw app_sg_id)
aws ec2 revoke-security-group-ingress \
  --group-id "$APP_SG" \
  --protocol tcp --port 8000 --source-group "$EDGE_SG"
```

## Diagnosis path (on `ec2_edge` + AWS CLI)

1. From `ec2_edge`, `curl -v --max-time 5 http://<app_private_ip>:8000/health` hangs and times out.
2. SSH to `ec2_app` via `ec2_edge` and run `ss -tlnp` + `curl http://127.0.0.1:8000/whoami` -> process is listening and healthy locally.
3. `tcpdump -nn -i any 'tcp port 8000'` on `ec2_app` shows **zero** inbound SYN packets (AWS drops disallowed SG packets at the ENI hypervisor layer before the guest OS sees them, unlike guest `iptables`).
4. Inspect Security Group rules:

   ```bash
   aws ec2 describe-security-groups --group-ids "$APP_SG" \
     --query 'SecurityGroups[0].IpPermissions'
   ```

## Fix

Restore the Security Group ingress rule:

```bash
aws ec2 authorize-security-group-ingress \
  --group-id "$APP_SG" \
  --protocol tcp --port 8000 --source-group "$EDGE_SG"
```

## Evidence

`[PASTE REAL OUTPUT HERE]` after running against Mode B Terraform.
