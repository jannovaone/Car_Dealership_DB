# Coursework revision notes

The starting point is a 2024 PostgreSQL 15.8 plain-text dump and the accompanying 16-page university report. The initial schema contains eight relations, 16 records per relation (128 total), primary/foreign keys, check constraints, indexes and a GiST-based exclusion constraint. The revised project preserves the original subject and eight-table structure, while correcting several functional and analytical issues.

| Original design | Issue | Revised design |
|---|---|---|
| Dump begins with `DROP DATABASE "j.novikova"`, creates an account-specific database, includes `\connect` and COPY stdin data | Can delete the old database; psql-specific syntax is not directly usable in the pgAdmin Query Tool; depends on ownership | Portable SQL scripts, regular INSERT statements, generated identity keys, isolated `dealership` schema; no automatic deletion |
| `deals.credit` boolean plus `credit` table | 16 loan records but only 10 sales marked financed; six contradictory loans | Credit existence determines financing status; one loan per sale; six contradictory loans omitted from the original sample |
| `staff.number_of_transactions` | Stored totals disagree with the actual sales table (originally one sale per manager) | Counts and revenue computed from deals in a view |
| Deals reference only a car | Actual purchased configuration unknown; joining all options duplicates sale rows | Deal stores both car and configuration, validates them together via a composite foreign key |
| Nullable customer, staff, car, date, sale price | Incomplete sales or invalid prices possible | Mandatory references, date and price, positive price constraint |
| NO loan amount/term/rate checks; no uniqueness on loan's deal ID | Impossible loan terms and multiple credit rows per deal could be accepted | CHECK, UNIQUE, and cross-table triggers on loan amount and sale price |
| `credit.size_of_payments` values such as 12, 24, 36 | Report says payment size; fixture looks like term lengths | Interpret as term in months, explicitly documented as a project assumption |
| Car/configuration relation has one row per car in fixtures | Many-to-many behavior not demonstrated; duplicate configurations exist | Deduplicate identical configuration triples (16 → 14); extend relationship to 47 valid pairs |
| Test drive has no customer link, old exclusion constraint covers one car, showroom and day | Cannot identify booking owner or show cancellation | Customer foreign key, status, partial unique index; cancel/unbook and rebook retained |
| Percentage column precision `numeric(3,1)` | 100 cannot be represented despite allowed range | `numeric(5,2)` with explicit 0–100 bounds |
| Customer passport example values and names in dump/report | Not suitable for public portfolio | Substitute obviously fictional identifiers, names, email domains and showroom labels; no original PDF/dump distributed |
| Top client query groups by manager | Same customer's purchases split across managers | Rank by customer first; attach serving managers afterward |
| Highest-price configuration query joins all available configurations | Can count configurations not sold | Use configuration of each actual deal; preserve ties via DENSE_RANK |
| Recent sales depend on CURRENT_DATE | 2024 sample can return no records when run now | Last eight calendar months anchored to the maximum available sale date |
| No repeatable setup or test suite | Difficult to verify | Standalone setup, Docker Compose, SQL checks, workflow for CI |

## Fixture lineage and design decisions

The 16 source catalog entries and 16 source deal dates and prices are preserved; their source configuration pair is retained after deduplication. The source credit flag is used to decide which of the conflicting old credit records to retain, not a claim that the real loan status is known. The original source includes no VIN, model names, stock quantities, currency, or actual loan repayment schedule. These were not invented as real dealership facts.

To make grouped analytics meaningful, the demo adds 80 fictional sales in July–December 2024, 53 new loan records, additional customers, one manager with no sales, and 80 test-drive bookings. The original 16 booking dates and catalog links are preserved; showroom labels and client assignments in these fixtures are synthetic. New options are illustrative available configurations, not real brand specifications. All amounts use a consistent illustrative unit. Salary is interpreted as an illustrative annual amount. The sales-commission view estimates commission using the current rate and is not a payroll calculation.

The project is intentionally SQL-first. It is a runnable relational database and analysis portfolio, not an API, frontend, or production-ready PII system. For real deployments, add role-based access, secret management, validated customer identity handling, physical inventory and a proper booking scheduler as needed.
