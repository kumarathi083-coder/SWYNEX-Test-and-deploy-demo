# Initial Work File & QA Assumptions (Task 04 — Test and Deploy Demo)

> **Project:** Simulated Recruitment Portal — Test and Deploy Demo (Curriculum V2 / Task 04)  
> **Source Inputs:** `data/original/practice-data.csv`, `data/original/data-dictionary.csv`, `data/baseline/task03-working-output.json`

## 1. Input Inventory & Preceding Task Baseline
- **Original Supplied Practice Data:** 24 synthetic records (`APPLICATION-0001`..`APPLICATION-0024`), 5 fields (`application_id`, `role`, `status`, `submitted_date`, `reviewer_role`).
- **Preceding Task Output (Task 03 Baseline):** `data/baseline/task03-working-output.json` (25 records: 24 original practice rows + `SYNTH-0001` from Task 02 API creation, with `status_history` carried forward from Task 03 review).

## 2. Recorded QA Assumptions & Demo Deployment Gate Decisions
1. **Synthetic Data Only:** No real PII, passwords, API keys, or production services are accessed or deployed.
2. **Local Demo Deployment:** "Deploy demo" is executed safely in a local/sandbox environment (`http://localhost:8083/`) with zero external hosting credentials required.
3. **Preserve Original Inputs Unmodified:** QA tests run in memory so `data/original/*` and `data/baseline/*` are never altered.
4. **No Silent Replacement:** Missing/empty fields and non-ISO `submitted_date` placeholders (`Submitted Date 1`..`5`) are preserved verbatim and flagged rather than silently overwritten.
5. **Pre-Deployment Gate Policy:** The demo is marked **READY FOR DEMO** only if **100%** of automated QA checks (`T01`–`T06`) pass, covering:
   - Normal workflow/API operations
   - Empty or missing inputs
   - Constraint violations (`status=archived`, invalid `application_id`)
   - Invalid state transitions (`closed -> pending`, self-transitions `open -> open`)
   - Unauthorized access (`viewer` attempting any mutation, `requester`/`agent` attempting self-approval `pending -> open`)
   - Missing mandatory audit reasons (`open -> pending` hold and `closed -> open` reopen)
