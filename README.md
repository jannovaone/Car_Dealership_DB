# Car Dealership Database

A relational PostgreSQL database for a car dealership: a catalog of vehicles and configurations, customer and employee records, sales, financing, and test-drive bookings. Originally developed as a database coursework project at Saint Petersburg State University (2024); subsequently refined into a reproducible SQL portfolio project.

**Stack:** PostgreSQL 15 • SQL • PL/pgSQL • pgAdmin 4 • Docker Compose • GitHub Actions

## What the project demonstrates

- Relational database design: eight tables, primary/foreign keys and a many-to-many configuration relationship.
- Business rules enforced with composite foreign keys, CHECK/UNIQUE constraints, a partial unique index and PL/pgSQL triggers.
- Transactional sale registration with optional financing; invalid credit details roll back the registration.
- Sales analytics using joins, CTEs, aggregate functions, window functions, ranking and views.
- Reproducible sample data, automated integrity tests and a version-controlled database setup.

## Database diagram

![Entity-relationship diagram](docs/erd.png)

PK = primary key; FK = foreign key; UQ = unique key. The composite FK validates the actual car–configuration pair.

The **cars** table is a catalog of sellable vehicle entries, not individual cars with VINs. A deal points to exactly one available car–configuration pair. A catalog entry can participate in multiple sales. Credit is optional and limited to one record per deal. Test drives are associated with a customer and catalog entry.

| Table | Purpose | Demo rows |
|---|---|---:|
| `cars` | Car catalog, prices and specifications | 16 |
| `cars_configuration` | Unique configuration combinations | 14 |
| `car_configuration_relation` | Available configurations per catalog entry | 47 |
| `client` | Demo customer records | 32 |
| `staff` | Demo sales employees | 17 |
| `deals` | Sales, actual price and purchased configuration | 96 |
| `credit` | Optional loan terms | 63 |
| `testdrive` | Test-drive bookings and outcomes | 96 |
| **Total** | | **381** |

## Quick start

Choose one method; do not run both setups in the same database.

### Option A — PostgreSQL + pgAdmin (no Docker required)

1. Create a new empty PostgreSQL database named `dealership` (or any name) in pgAdmin.
2. Open **Query Tool** on that database, not on the original coursework database.
3. Open and execute [setup.sql](setup.sql) in its entirety. It creates the `dealership` schema, tables, demo data, views and functions.
4. Refresh **Schemas → dealership → Tables** to see all eight tables.
5. Execute:

```sql
SELECT * FROM dealership.v_monthly_sales ORDER BY month;
SELECT * FROM dealership.v_staff_performance ORDER BY revenue DESC;
```

Open [sql/04_analytics.sql](sql/04_analytics.sql) to analyse the sample data. Select and run queries individually in pgAdmin to inspect each result. Execute [tests/test_integrity.sql](tests/test_integrity.sql) on a fresh demo database to run all checks; the Messages tab should end with `ALL INTEGRITY TESTS PASSED`.

### Option B — Docker Compose

Install Docker with the Compose plugin. From the project root:

```bash
docker compose up -d --wait
docker compose exec -T db psql -U dealership -d dealership -c "SELECT * FROM dealership.v_monthly_sales ORDER BY month;"
docker compose exec -T db psql -U dealership -d dealership -v ON_ERROR_STOP=1 -f /project/sql/04_analytics.sql
docker compose exec -T db psql -U dealership -d dealership -v ON_ERROR_STOP=1 -f /project/tests/test_integrity.sql
```

Connection from pgAdmin: host `localhost`, port `55432`, database/user `dealership`, password `dealership_demo` (or the password configured in a local `.env`). The port is bound to the local machine. The included password is for a disposable local demo only.

`docker compose down` stops the demo while preserving data. Initialization happens on the **first** start of an empty Docker volume. To start over, `docker compose down -v` deletes the project's database volume and all data in it; then run the start command again. Do not use the volume-deletion command if you need to keep changes.

### Option C — psql

With PostgreSQL running, create a new empty database and run:

```bash
psql -d dealership -v ON_ERROR_STOP=1 -f setup.sql
psql -d dealership -v ON_ERROR_STOP=1 -f sql/04_analytics.sql
psql -d dealership -v ON_ERROR_STOP=1 -f tests/test_integrity.sql
```

Add your local connection parameters (`-h`, `-p`, `-U`) as necessary.

## Analytical examples

The 12 queries cover catalog filtering, joined sales history, monthly revenue, employee performance, customer lifetime spending, the highest-priced actual configuration, brand revenue share, month-over-month growth, financing penetration and test-drive activity.

Here is an example of using a window function to rank brands by revenue:

```sql
SELECT auto_firm, COUNT(*) AS sales, SUM(price) AS revenue,
       DENSE_RANK() OVER (ORDER BY SUM(price) DESC) AS revenue_rank
FROM dealership.v_deal_details
GROUP BY auto_firm
ORDER BY revenue_rank, auto_firm;
```

Actual results from the included demo data:

| Brand | Sales | Revenue (demo units) | Revenue share |
|---|---:|---:|---:|
| Mercedes | 24 | 2,179,500 | 32.41% |
| Porsche | 24 | 2,056,500 | 30.58% |
| Lexus | 24 | 1,416,000 | 21.06% |
| BMW | 24 | 1,072,500 | 15.95% |
| **Total** | **96** | **6,724,500** | **100.00%** |

**These figures describe synthetic demonstration data, not a real dealership or market.** See [sample results](docs/sample-results.md) for additional outputs and [revision notes](docs/revision-notes.md) for the reasoning behind changes to the coursework.

### Safe example: register a sale with a loan

```sql
BEGIN;
SELECT dealership.register_sale(
    1, 1, 1, 1, DATE '2025-01-15', 57000,
    true, 30000, 5.5, 24
);
ROLLBACK;
```

The function registers the sale and the loan in one operation. For a cash sale, omit the last three financing arguments. The demo rolls back on purpose so it does not change the sample dataset.

## Testing

The schema, seed, views, all 12 analytical queries, transactional demo and 18 integrity-test groups were executed successfully against a real PostgreSQL 15.20 instance. The standalone setup was also executed in a separate clean database, with the integrity checks repeated. [Test output](docs/test-results.txt).

The SQL test script covers constrained prices, required columns, unknown customers, unsupported configurations, duplicate identifiers, commission ranges, loan uniqueness and amount constraints, duplicate active test-drive slots, cancellation/rebooking, transactional rollback, and the correctness of analytical aggregates. Tests roll back row changes; identity sequences can advance (gaps are normal). A GitHub Actions workflow is included to run the checks on future pushes and pull requests.

The Docker Compose configuration and CI workflow are supplied for reproducible use; they were not themselves executed in the development environment.

## Repository layout

```text
Car-Dealership-Database/
├── README.md
├── setup.sql                       # Single-file pgAdmin installation
├── docker-compose.yml
├── .env.example
├── .github/workflows/sql-tests.yml   # Automated PostgreSQL checks
├── sql/
│   ├── 01_schema.sql               # Tables, constraints, indexes, triggers
│   ├── 02_seed.sql                 # Deterministic demo fixtures
│   ├── 03_views_and_functions.sql  # Four analytical views and sale function
│   ├── 04_analytics.sql            # 12 business-oriented analytical queries
│   └── 05_demo_transaction.sql     # Reversible sale demonstration
├── tests/test_integrity.sql
└── docs/
    ├── erd.png
    ├── erd.dot
    ├── revision-notes.md
    ├── sample-results.md
    ├── test-results.txt
    └── quickstart-ru.md
```

## Scope and limitations

- The original car specifications and 16 original sale dates/prices are kept. Extra records are synthetic; all names, email addresses, document identifiers and showroom labels are fictitious.
- The model includes catalog entries, not physical inventory, vehicle VINs, supplier procurement or stock movements. It is not a full dealer management system.
- Monetary values are illustrative common currency units; no exchange rates or real loan products are implied.
- The booking rule assumes one active booking per catalog entry, showroom and day. It does not schedule physical cars or hourly time slots.
- A single loan is allowed per sale. No repayment schedule or historical commission-rate ledger is modeled.
- The scripts install into a fresh database/schema, not as an in-place migration of the old dump.

**Author:** Zhanna Novikova (Applied Mathematics and Informatics, SPbU).
