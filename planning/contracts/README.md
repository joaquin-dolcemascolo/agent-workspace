# Contracts

The boundary between apps. Anything one app depends on from another lives here. Anything internal to an app does not.

Rule for placement: if another app can observe it, or two apps must agree on a value, it is a contract and goes here. Generated code is not a contract. It is derived from the backend's OpenAPI file, which is the source of truth for endpoint shapes.

## Global rules

- **Errors:** _(format of error responses, and the codes that exist)_
- **Pagination:** _(shape of list responses, default size, ordering)_
- **Authentication:** _(how clients authenticate, token lifetime, refresh)_
- **Dates and time zones:** _(format on the wire, which zone)_
- **Naming on the wire:** _(casing of fields and enum values)_
- **Compatibility:** _(the backend supports the current client version and the previous one. Removing or renaming anything is done in two steps: expand, then contract.)_
- **Clients must tolerate:** unknown fields, unknown enum values, and unknown error codes (handle them by HTTP status).

## Areas

One file per area, named after the area, for example `orders.md` or `auth.md`. An area file stays under about 200 lines: if it grows past that, split the area. Status is `accepted`: an area enters the index through a merged `CONTRACT` task, or through the bootstrap skeleton (see `planning/kickoff/architect.md`). A new area starts as a `CONTRACT` issue in `Proposed` whose body carries the contract text; the owner approves that text by moving it to `Todo`. A `CONTRACT` task that changes the Global rules names the area `global`. Each file holds states, roles, and the rules specific to that area. Edit in place: history lives in git and in `planning/coordination/decisions.md`, never as amendments inside the file.

| Area | File | Status |
|---|---|---|
| _(none yet)_ | | |

## Endpoint shapes

Not written here. See the generated OpenAPI file in the backend (`apps/api/openapi.json`, see `planning/DEV_ENV.md`). Each operation has exactly one tag, equal to the name of an area. That tag is how a change to an endpoint maps to its area.
