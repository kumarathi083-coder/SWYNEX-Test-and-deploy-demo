# SWYNEX — Test and Deploy Demo (Task 04)

> **Curriculum V2 / Task 04 — Full Stack Development Internship**  
> Pre-deployment **QA report** and **local demo** testing **invalid state transitions**, **unauthorized RBAC access**, **missing inputs**, and **constraint violations** against the Task 03 baseline.  
> *All records and identifiers in this repository are fictional/synthetic practice inputs.*

---

## 1. Repository Structure & Deliverables

| Path | Purpose |
| :--- | :--- |
| [data/original/practice-data.csv](data/original/practice-data.csv) | Untouched original practice dataset (24 synthetic records, 5 fields) |
| [data/original/data-dictionary.csv](data/original/data-dictionary.csv) | Original field definitions and expected units |
| [data/original/mock-input.json](data/original/mock-input.json) | Untouched original JSON representation |
| [data/original/validation-template.csv](data/original/validation-template.csv) | Original validation test template (`T01`–`T03`) |
| [data/baseline/task03-working-output.json](data/baseline/task03-working-output.json) | Preceding Task 03 working output baseline (25 synthetic records) |
| [data/synthetic/synthetic-qa-cases.json](data/synthetic/synthetic-qa-cases.json) | 11 clearly labeled `[SYNTHETIC]` QA test cases (`QA-01`–`QA-11`) |
| [work/initial-assumptions.md](work/initial-assumptions.md) | QA assumptions and pre-deployment gate decisions |
| [scripts/qa-core.ps1](scripts/qa-core.ps1) | In-memory store, filter validation, RBAC transition engine |
| [scripts/run-qa.ps1](scripts/run-qa.ps1) | Automated QA test runner generating gate summary & evidence |
| [scripts/serve-demo.ps1](scripts/serve-demo.ps1) | Local demo server (`http://localhost:8083/`) |
| [web/index.html](web/index.html) | Interactive QA & Demo web page (vibrant primary palette, light/dark mode) |
| [qa/QA-REPORT.md](qa/QA-REPORT.md) | Structured QA report (`READY_FOR_DEMO`, 11/11 passed) |
| [qa/qa-summary.json](qa/qa-summary.json) | Machine-readable QA gate summary |
| [output/working-output.json](output/working-output.json) & [working-output.csv](output/working-output.csv) | Post-QA working output snapshots |
| [validation/validation-results.csv](validation/validation-results.csv) & [test-evidence.log](validation/test-evidence.log) | Observed validation evidence (`T01`–`T06`) |

---

## 2. Original-to-Output Workflow

```mermaid
flowchart LR
    A["Original Inputs\n(data/original/*)"] --> B["Preceding Task 03 Output\n(data/baseline/task03-working-output.json)"]
    B --> C["QA Core & RBAC Engine\n(scripts/qa-core.ps1)"]
    S["11 Synthetic QA Cases\n(data/synthetic/synthetic-qa-cases.json)"] --> D["Automated QA Runner\n(scripts/run-qa.ps1)"]
    C --> D
    D --> E["QA Report & Gate\n(qa/QA-REPORT.md, qa/qa-summary.json,\nvalidation/*, output/*)"]
    E --> F["Local Demo Portal\n(web/index.html on localhost:8083)"]
```

---

## 3. Setup & Reproduce Locally

### Run Automated QA Suite (`T01`–`T06`, 11 Cases)
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\run-qa.ps1
```

### Start the Local Demo Portal
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\serve-demo.ps1 -Port 8083
```
Open `http://localhost:8083/`.

---

## 4. Validation Evidence (`T01`–`T06` — `READY_FOR_DEMO`)

Full results are recorded in [validation/validation-results.csv](validation/validation-results.csv), [validation/test-evidence.log](validation/test-evidence.log), and [qa/QA-REPORT.md](qa/QA-REPORT.md).

| Group | Test Case | Cases Tested | Result |
| :--- | :--- | :--- | :--- |
| `T01` | Normal input (baseline list & filter) | `QA-01` (HTTP `200`) | **PASS** |
| `T02` | Missing or empty input | `QA-02`, `QA-03` (HTTP `400`) | **PASS** |
| `T03` | Constraint violation (`status=archived`) | `QA-04` (HTTP `400`) | **PASS** |
| `T04` | Invalid state transitions (`closed->pending`, `open->open`) | `QA-05` (`403`), `QA-06` (`400`) | **PASS** |
| `T05` | Unauthorized access (`viewer`, `requester`, `agent`) | `QA-07`, `QA-08`, `QA-09` (HTTP `403`) | **PASS** |
| `T06` | Mandatory audit reason guard (`closed->open`) | `QA-10` (`400`), `QA-11` (`200`) | **PASS** |

---

## 5. Assumptions & Limitations
- Synthetic/fictional inputs only; no real PII, credentials, or external hosting accounts.
- In-memory store resets on server restart; targets Windows PowerShell 5.1+ (cross-platform requires `pwsh`).
