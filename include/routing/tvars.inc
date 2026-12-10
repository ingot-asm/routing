// ============================================================================
//  routing/tvars.inc — per-thread state of Routing: the matched route and its parameters.
//  TVAR name, size[, align]: one copy per thread at context + T<name> (zero at
//  thread start). The build merges the selected modules' files, in layer
//  order, into build/<target>/tvars.inc (tools/modules.sh): scalars (no
//  align argument) first, so TLDG/TSTG reach them, then the arrays.
//  Line-start // comments and trailing /* */ comments only.
// ============================================================================
TVAR _route_param_count, 8
TVAR _current_route, 8
TVAR _route_params, 128, 16
