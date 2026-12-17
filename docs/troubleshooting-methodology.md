# Troubleshooting methodology

This is the loop every scenario in this repo follows. It is the same loop a
cloud support engineer uses on a live ticket.

## 1. Understand the symptom

- Restate the problem in one sentence, in the customer's words.
- Ask: what changed? When did it start? Is it all users or some? Every request or some?
- Get an exact error message, a timestamp and one failing example (URL, host, command).

## 2. Scope it

- **Blast radius:** one user, one region, one replica, everyone?
- **Intermittent or constant:** intermittent errors behind a load balancer usually
  mean one bad backend. Constant errors usually mean a shared dependency.

## 3. Form hypotheses, cheapest test first

Work the stack bottom-up or follow the request path. For a web request:

```text
client -> DNS -> network path (routing, VPN, firewall, SG/NACL) -> load balancer
       -> TLS -> backend process -> backend dependency (DB, disk, memory)
```

| Layer | Quick test |
|-------|------------|
| DNS | `dig +short name`, `dig @server name`, check TTL |
| Reachability | `ping`, `mtr`, `nc -zv host port` |
| Firewall | `iptables -L -n -v` (counters!), SG/NACL rules, timeout vs refused |
| Listener | `ss -tlnp` on the server |
| TLS | `openssl s_client -connect host:443 -servername name`, `openssl x509 -noout -dates -subject -ext subjectAltName` |
| Load balancer | access logs with upstream address and status, `curl` loop |
| Application | logs (`docker logs`, `kubectl logs --previous`), `/health` |
| Resources | `df -h`, `df -i`, `top`, `vmstat`, `docker stats`, OOM events |
| Identity | `aws sts get-caller-identity`, policy simulator, token claims |

Useful rules of thumb:

- **Connection refused** = host reachable, nothing listening (or a REJECT rule).
- **Connection timed out** = packets silently dropped (firewall DROP, SG, routing, dead host).
- **Works by IP but not by name** = DNS.
- **Works from inside, fails from outside** = firewall, SG, NACL, LB or ingress.
- **Disk full but `du` disagrees** = a deleted file still held open (`lsof +L1`).

## 4. Collect evidence

Save real output (`make evidence S=NN`). Note the time. Evidence beats memory
when you write the RCA.

## 5. Fix the smallest thing

Apply the least risky change that restores service. Prefer reversible changes.
Record exactly what you changed.

## 6. Verify

Run the same test that showed the failure. It must now pass (`make verify S=NN`).
Confirm with monitoring (probe success, error rate back to baseline).

## 7. Communicate

- **Ticket update:** what we found, what we changed, what the customer should see now.
- **RCA:** root cause, contributing factors, prevention. No blame.
- **KB article:** so the next engineer (or the customer) can self-serve.

## Communication style

- Short sentences. Plain words. State facts, then the next step.
- Say what you know, what you do not know yet, and when you will update.
- Never guess in writing. "We are checking X" is better than a wrong cause.
