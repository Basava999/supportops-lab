# Evidence directory (Scenario 11 - Mode B AWS)

Scenario 11 requires live AWS credentials and is currently **UNVERIFIED**.
Once you have run `make tf-apply`, run:

```bash
make cycle S=11
```

This will execute `verify.sh -> inject.sh -> verify.sh -> evidence.sh -> fix.sh -> verify.sh`
and populate real outputs in `evidence/cycle.txt` and `evidence/diagnosis.txt`.
Then replace the `[PASTE REAL OUTPUT HERE]` placeholders in `diagnosis.md`, `rca.md`,
and `ticket.md`, and run `make tf-destroy` when finished.
