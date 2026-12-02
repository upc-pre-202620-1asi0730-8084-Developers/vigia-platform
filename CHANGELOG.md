# Changelog

## [1.2.1] - 2026-12-02

### Changed
- Keep local verification scripts, screenshots, review records and test results outside version control.
- Update documentation references after removing local verification artifacts from the repository.

## [1.2.0] - 2026-11-30

- Reject dispatches whose departure date is earlier than the current date in Lima.
- Return validation messages without the parameter name that .NET appends to argument errors.

## [1.1.1] - 2026-11-30

- Reject material orders dated earlier than the current date in Lima.

## [1.1.0] - 2026-11-30

- Record net dispatch weighing with tolerance review and issue delivery guides that are required before departure.
- Let site residents request materials for the projects assigned to them.
- Start trips in a single transaction and link GPS reports to the active trip in chronological order.
- Enforce project ownership on receptions, store reception photos in MySQL and close conformant receptions in a single transaction.
- Add the public contact request endpoint used by the landing page.
- Show Bearer authentication for every protected operation in Scalar.
- Deploy new commits on main to the Azure VM automatically, backing up the database before each update.

## [1.0.0] - 2026-11-14

- Publish the .NET API with Scalar OpenAPI documentation and authenticated role-based access.
- Persist projects, inventory, ordering, fleet, transit, receptions, discrepancies and activity history in MySQL.
- Apply versioned EF Core migrations through a separate deployment command, with safeguards for existing schemas.
- Deploy the API, MySQL and Caddy HTTPS on an Azure Ubuntu VM using Docker Compose and persistent volumes.
- Provision the initial production administrator without local demonstration records.
