// ============================================================================
//  The router's registrations (include/registry.inc; Router.<arch>.s). The
//  routes themselves are the app's: Route_get … (ingot.inc) in routes/web.s.
// ============================================================================
.include "ingot.inc"

HOOK HOOK_BOOT, -90, _routes_boot               /* sort the routes registry by order (stable) */
HOOK HOOK_REQUEST_START, 30, _router_reset      /* no matched route, no parameters */
HOOK HOOK_DISPATCH, 0, _router_handle           /* match, the route's middleware, the controller */
COMMAND "route:list", _cmd_route_list
