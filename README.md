# vigia-platform

## Azure deployment

Deployment now targets an Ubuntu VM in Azure, with the API and MySQL managed by Docker Compose and Caddy providing HTTPS. The frontend remains on Firebase Hosting. Follow [the Azure resource and deployment guide](deploy/azure/README.md).

The API supports one-off `--migrate` and `--bootstrap-admin` operations, persistent Data Protection keys through `DataProtection__KeysPath`, forwarded headers from `ReverseProxy__KnownProxy`, opt-in production Scalar through `OpenApi__Enabled=true`, and a database connectivity endpoint at `/health`. Production startup does not run the local demo setup. Private development settings are excluded from publish output.

## Database migrations

Requires .NET 10 and MySQL. Store `ConnectionStrings:DefaultConnection` in user-secrets for `VigiaPlatform.API`; do not commit database credentials.

For the first migration, use an empty database. Existing databases created with `EnsureCreated()` must be preserved or backed up and transitioned separately; do not apply `InitialCreate` over their existing tables.

Both Development startup and the `--migrate` operation reject a nonempty database that does not have this migration chain's initial history entry, before changing its schema. In Rider, select a profile connected to the migrated database. Configure the intended isolated database explicitly before starting the API.

```powershell
$env:ASPNETCORE_ENVIRONMENT = "Development"
dotnet ef database update --project VigiaPlatform.API
```

Development startup applies pending migrations. Demo data is opt-in and only allowed in a database prefixed `vigia_local_`. Production startup does not apply migrations or seed sample data. Apply migrations separately during deployment, before starting the new API version. Generate a SQL script for review with:

```powershell
dotnet ef migrations script --project VigiaPlatform.API --output migration.sql
```

Commit each migration with its designer file and `AppDbContextModelSnapshot`. Coordinate schema changes through one migration branch at a time, based on the current `develop` model. Do not use `EnsureCreated()` with migrations.

## Run locally without helper scripts

### 1. Prerequisites and repository

- Install the .NET 10 SDK (`dotnet --list-sdks` must include 10.x).
- Use MySQL 8 with a database dedicated to this project. Docker is optional.
- Run the following commands in PowerShell. Replace password placeholders with your own local passwords; do not commit them.

```powershell
git clone https://github.com/upc-pre-202620-1asi0730-8084-Developers/vigia-platform.git
cd vigia-platform
dotnet restore VigiaPlatform.API
```

### 2. Choose an isolated database and available ports

Do not use another project's database or stop its services. The example below uses `vigia_local_demo` and MySQL port 3307; change the names and port if they are already in use. Existing MySQL installations can use their own port and an empty dedicated database instead of Docker.

For an optional separate MySQL container:

```powershell
docker run --name vigia-mysql-local `
  --publish 127.0.0.1:3307:3306 `
  --env MYSQL_ROOT_PASSWORD=REPLACE_WITH_ROOT_PASSWORD `
  --env MYSQL_DATABASE=vigia_local_demo `
  --env MYSQL_USER=vigia_local_app `
  --env MYSQL_PASSWORD=REPLACE_WITH_APP_PASSWORD `
  --mount source=vigia_mysql_local_data,target=/var/lib/mysql `
  --detach mysql:8.4
```

Wait until MySQL is ready before starting the API. A pre-existing volume keeps its original database users and passwords; changing environment values does not reset it.

### 3. Configure the connection and optional demonstration accounts

```powershell
dotnet user-secrets set "ConnectionStrings:DefaultConnection" "Server=127.0.0.1;Port=3307;Database=vigia_local_demo;User=vigia_local_app;Password=REPLACE_WITH_APP_PASSWORD;" --project VigiaPlatform.API
```

For a first local demonstration with the three roles and linked example records:

```powershell
dotnet user-secrets set "Development:SeedDemoData" "true" --project VigiaPlatform.API
dotnet user-secrets set "Development:DemoPassword" "REPLACE_WITH_A_LOCAL_PASSWORD" --project VigiaPlatform.API
```

Choose a demonstration password of at least 10 characters. The accounts are `admin.local`, `warehouse.local` and `site.local`; newly created accounts use that password. Existing accounts are not reset by reseeding. This manual setup does not generate `.local/access.json`.

Demo seeding is opt-in, runs only in Development and requires a database name starting with `vigia_local_`. To run without example data, set `Development:SeedDemoData` to `false`. Self-registration creates a site-manager account, not an administrator. User secrets stay outside the repository.

### 4. Start the API and open Scalar

```powershell
$env:ASPNETCORE_ENVIRONMENT = "Development"
dotnet run --project VigiaPlatform.API --no-launch-profile --urls http://localhost:5125
```

Development startup applies the migration chain to the selected database and then runs the optional demo setup. The database user must have the required migration permissions. Startup refuses unrelated existing tables without the initial migration history; use a new empty database instead of applying migrations over another project's data.

- Health: `http://localhost:5125/health`.
- API: `http://localhost:5125/api/v1`.
- Scalar: `http://localhost:5125/scalar`.

If 5125 is occupied, select another available API port, for example `--urls http://localhost:5135`, and set `VITE_BACKEND_URL` to that address in the frontend's `.env.development.local`. These commands do not detect or resolve conflicts automatically. Stop the local API with Ctrl+C.

Sign-in returns an ASP.NET Core opaque bearer token lasting eight hours. The frontend sends it on API requests and clears its session on sign-out or an unauthorized response. Configure persistent Data Protection keys before deploying multiple or ephemeral backend instances.

### 5. Start the frontend

In the frontend repository, follow its README: install dependencies, configure the local API address and run `npm run dev`. The development proxy forwards `/api/v1` to the configured backend. Firebase Hosting and the Azure deployment are independent of this local setup.

## Build and verification

```powershell
dotnet build VigiaPlatform.API -c Release
```

Check `/health` and exercise the authenticated operations in Scalar using local accounts. Automated local HTTP helper scripts and their outputs are not distributed in this repository. Native checks remain in `tests/VigiaPlatform.IntegrationChecks`; they require a separately configured local MySQL connection with permission to create isolated test databases. Review their configuration before running them.

## Resident material requests (US-03)

`GET /api/v1/orders/request-catalog` returns assigned projects and requestable material IDs/names/units to `SITE_MANAGER`; it does not expose warehouse stock. `ADMIN` can request the full catalog. Projects must be assigned by the authenticated account ID in `ManagerId`; changing a display name does not grant access. Materials with no project association are shared catalog entries; project-specific materials are restricted to that project.

`POST /api/v1/orders/requests` accepts `projectId`, `priority` (`LOW`, `AVERAGE`, `HIGH`), `date` (`yyyy-MM-dd`), `observations` and `items` containing `materialId`, positive integer `quantity` and optional `observation`. The server resolves project/material names and units, derives the requester from authentication and generates the `SOL-...` code. It returns `201` with the existing order resource in `PENDING`. Invalid lines return `400`, an unassigned project or role returns `403`, and a generated-code conflict returns `409`. Submission makes the request available in the warehouse pending queue; it does not automatically approve it.

Residents can query `/orders` (including existing status/code filters) and `/orders/{id}` only for their own account. Other residents' IDs and historical unowned orders return `404`. Warehouse/admin list and review permissions remain; legacy creation, status changes and attached-file mutation are not opened to residents. No ownership is inferred from `requesterName`.

Apply the additive `AddOrderRequesterAccount` migration through the existing controlled deployment sequence. Existing rows retain `NULL` ownership and remain available to warehouse/admin. Review a separate controlled backfill if historical resident access is required. Do not rewrite `InitialCreate` or run migrations against an old EnsureCreated database. Production catalog loading remains a separate reviewed operation; do not enable the local demo seeder there. Scalar documents the new routes without replacing its existing setup.

Use a separate local database to verify the resident request workflow. HTTP verification helpers are maintained outside version control.

The checks exercise assigned catalog access, spoofed identity fields, validation, isolation between accounts with equal display names, warehouse review and historical-order access. They create local-only fixtures and never contact Azure.

## Dispatch net weighing (US-04 / TS-02)

`POST /api/v1/dispatches/{dispatchId}/weighing` records net cargo weight in kg for an `IN_PREPARATION` dispatch with an assigned vehicle. `ADMIN` and `WAREHOUSE_MANAGER` can record and query measurements; residents cannot use these routes. The API returns `201` and a resource `Location`, `404` for an unknown dispatch, `400` for invalid values and `409` for an incompatible state, conflicting retry or concurrent modification. Scalar keeps these operations under **Dispatches**.

```json
{
  "weightKg": 1000.125,
  "expectedWeightKg": 1000,
  "toleranceKg": 2,
  "requestId": "17877d26-32e2-40bc-98e8-e7cd5cdbb6cf"
}
```

The warehouse supplies the expected net weight and absolute tolerance in kg. The server compares `abs(weightKg - expectedWeightKg) <= toleranceKg`, including the boundary. It never infers kg from piece/unit counts, subtracts a vehicle's tare implicitly or invents a default tolerance. Measurements support up to three decimals and the storage range of `decimal(12,3)`; weights must be positive and tolerance may be zero. Supply both comparison fields or neither. A weight-only request is saved as `NOT_EVALUATED`, with review required, rather than classified as acceptable without evidence.

`GET /api/v1/dispatches/{dispatchId}/weighing` returns the measurement history; appending `/{weighingId}` retrieves one record belonging to that dispatch. Records retain the authenticated operator, UTC time and vehicle/load snapshot. There is no edit/delete route for weighing history. An optional UUID `requestId` makes identical retries return the original resource without duplicate measurement, timeline or audit records. Reusing it with different values returns `409`.

Dispatch resources now include `latestWeighing` and `requiresWeightReview`. Vehicle or material-line changes invalidate the old measurement for the current load while preserving its original comparison and history. A new valid weighing clears that weight review. Aggregate version checking rejects stale writes, and the weighing, dispatch timeline and activity audit are committed together. A review flag does not introduce another dispatch status. Guide issuance and departure require the current weighing to be within tolerance.

Apply `AddDispatchNetWeighings` after `AddOrderRequesterAccount`, preserving the existing migration chain. Historical dispatches receive version zero and no fabricated measurements. The frontend provides weighing and guide issuance. Azure publication remains a separate release task.

Use a separate local database for weighing verification. The HTTP checks cover precision, both sides of the tolerance boundary, missing comparison data, authentication, audit, load/vehicle changes, replay and simultaneous retries. The .NET integration checks also force a weighing audit failure and a stale concurrent write to verify transactional rollback.

`POST /api/v1/dispatches/{dispatchId}/delivery-guide` accepts `driverName`, `carrierName` and an optional UUID `requestId`. Warehouse/admin can issue one guide only for an assigned vehicle with a current, conforming weighing. `GET` on the same path retrieves its immutable cargo, vehicle, weighing and operator snapshot. Identical retries reuse the original guide; conflicting requests return `409`. Scalar documents both operations under Dispatches.

Apply `AddDispatchDeliveryGuides` after `AddDispatchNetWeighings`. Existing dispatches receive no fabricated guides. Issuing a guide authorizes departure and locks load, vehicle and new weighing changes. Moving to `IN_TRANSIT` requires this authorization; cancellation preserves the guide and revokes authorization. Upcoming arrivals expose the guide number and driver for the resident's later receipt workflow. Receipt verification remains a separate integration task.

Use an isolated local API for delivery-guide verification. The checks cover authorization, snapshots, exact replay, concurrent issuance, cancellation and departure, alongside the existing weighing and order regressions.

Fleet registration validates normalized plates, brand/model and GPS lengths, and positive capacity at the stored precision. Occupied GPS responses include `assignedLicensePlate`; assigning the same device again retains its position, while replacing or unlinking it clears the previous device position. Position requests require both coordinates, including when either value is legitimately zero.

Geofences use a circular center and a radius of 10 to 50,000 meters. Job-site IDs reference existing projects. A company/site can register one new geofence; concurrent duplicates return `409`. Apply `AddGeofenceSiteRegistrations` after `AddDispatchDeliveryGuides`. It reserves existing company/site keys against their first geofence without deleting duplicate historical records. New geofence and site registration are committed atomically. Verify geofences against an isolated local API. Device timestamp ordering and active dispatch/route association are implemented by the departure flow below.

## Dispatch departure and GPS tracking (US-06 / TS-08)

Warehouse/admin starts the actual trip with `POST /api/v1/dispatches/{id}/departure`. `GET` on the same path supplies warehouse geofences, the destination project geofence, paired GPS and any existing trip. The body contains `originGeofenceId`, a future ISO-8601 `estimatedArrival`, `plannedPath` with 2–500 `{latitude,longitude}` points, and a non-empty UUID `requestId`. The path starts inside the chosen warehouse circle and ends inside the dispatch project circle. Actor, actual departure time, vehicle and destination are determined by the server.

Current conforming weighing, an issued guide, the assigned vehicle and a paired GPS are required. Only one active trip or unfinished in-transit dispatch may reserve that vehicle. Route, GPS binding, dispatch state/timeline and activity are saved atomically. Exact UUID/payload retries return the original route (`201`), including after arrival or closure; a different request conflicts. `PATCH /dispatches/{id}/status` cannot start transit, and legacy `POST /routes` returns `409 START_TRIP_REQUIRED`. Clients must use the departure operation instead. Existing route queries and historical records remain available.

`POST /api/v1/telemetry/reports` accepts `gpsDeviceId`, required `latitude` and `longitude`, optional ISO-8601 `timestamp` and optional `speedKmh` (0–300). Timestamps default to server time, cannot predate 1970 or exceed server time by five minutes, and retain UTC microsecond precision. Older reports or conflicting payloads at the same timestamp return `409`; exact replays return `200` without another route position. Vehicle position, current trip history, alerts and activity commit together. Optimistic concurrency prevents stale reports, device replacement and trip closure from silently overwriting each other.

An unknown GPS is retained as an unassociated event (`accepted:false`, `recorded:true`). A paired GPS without an active trip updates only the ordered vehicle position (`tracked:false`, `reason:NO_ACTIVE_TRIP`). GPS devices from another company are rejected. GPS replacement and manual vehicle-position edits are blocked while the trip is active. Arrival releases route tracking and raises the geofence-entry event; it does not certify receipt or automatically complete the dispatch. A vehicle with an unfinished in-transit dispatch remains unavailable for another departure.

Upcoming arrivals includes the real route ID, origin, departure time and estimated arrival. Residents can read only routes/arrivals for their assigned projects. The destination notice is persisted in-app information refreshed by the frontend; email, push and physical GPS-device acceptance are outside this implementation. Telemetry ingestion continues to require the authenticated warehouse/admin bearer token. Route resources identify `trackingSource` (`DEVICE` or historical `LEGACY`), `trackingActive`, `gpsDeviceId` and `departureRequestId`.

Apply `AddDispatchTripsAndPositionOrdering` after `AddGeofenceSiteRegistrations`. Existing positions retain no invented timestamp; historical routes acquire no fictitious dispatch/GPS binding. Verify the migration against an isolated demo database with the native integration checks. Scalar remains the API documentation. Azure migration/publication belongs to the final release session.

Row 13 contract guard: order-to-dispatch planning must resolve the order's project name snapshot to exactly one existing project. Missing or duplicate names return a validation error without creating a dispatch, rather than selecting an arbitrary site or returning an unhandled query exception. The current order model does not persist a canonical project ID; retaining it is a separate model change. Existing unique-name flows and numeric dispatch/vehicle identifiers remain compatible. Native integration checks cover the ambiguous-name transaction, and frontend integration-contract tests retain weighing/guide IDs and distinguish route arrival from dispatch completion.

Discrepancy boundary reviewed in row13: case resources link textual `dispatchId` and `receptionId` to numeric resource IDs. Closing requires a determined liability; the current API permits an omitted resolution summary. Conflict responses may be plain text, so contract verification does not assume every error is JSON. The local report checks case linkage, timeline, closure and PDF response; it records unassigned-resident PDF access and URL-only evidence as open findings for rows15/16 and Andre's handoff. A reference URL is not proof of an uploaded file.
