// ============================================================================
//  Illuminate\Routing\Router — matches "/posts/{slug}" style URIs
//  The routes are the `routes` registry: the app's Route_get / Route_post …
//  (ingot.inc) in routes/web.s; records RT_* (ROUTE_SIZE, registry.inc),
//  sorted by order once at boot (_routing_routes_boot), so declaration order holds.
//  No routes registered: nothing matches (every request 404s).
// ============================================================================
.include "ingot.inc"

.equ MAX_PARAMS, 4

SECTION_DATA
.p2align 3
// each param: name ptr, name len, value ptr, value len

// bool _routing_route_match_uri(pattern_cstr, path, len) — fills _route_params
FN _routing_route_match_uri
    TLA x9, T_route_params
    mov x10, #0                     // param count
    mov x3, x0                      // pattern cursor
    mov x4, x1                      // path cursor
    add x5, x1, x2                  // path end
1:  ldrb w6, [x3]
    cbz w6, 8f
    cmp w6, #123                    // '{'
    b.eq 3f
    cmp x4, x5
    b.hs 9f
    ldrb w7, [x4]
    cmp w6, w7
    b.ne 9f
    add x3, x3, #1
    add x4, x4, #1
    b 1b
3:  add x3, x3, #1
    mov x11, x3                     // name start
4:  ldrb w6, [x3]
    cbz w6, 9f
    cmp w6, #125                    // '}'
    b.eq 5f
    add x3, x3, #1
    b 4b
5:  sub x12, x3, x11                // name len
    add x3, x3, #1
    mov x13, x4                     // value start
6:  cmp x4, x5
    b.hs 7f
    ldrb w7, [x4]
    cmp w7, #47
    b.eq 7f
    add x4, x4, #1
    b 6b
7:  cmp x4, x13
    b.eq 9f                         // empty segment never matches
    cmp x10, #MAX_PARAMS
    b.hs 1b
    lsl x14, x10, #5
    add x14, x9, x14
    stp x11, x12, [x14]
    sub x15, x4, x13
    stp x13, x15, [x14, #16]
    add x10, x10, #1
    b 1b
8:  cmp x4, x5
    b.ne 9f
    TSTG x10, T_route_param_count, x11
    mov x0, #1
    ret
9:  mov x0, #0
    ret

// (entry, method_mismatch) _routing_router_match() — after method spoofing: a POST
// form's _method field (PUT, PATCH, DELETE) becomes the request method
FN _routing_router_match
    ENTER
    bl _http_request_spoof_method
    REG_BOUNDS x19, x23, routes
    mov x20, #0                     // saw a URI match with another method
1:  cmp x19, x23
    b.hs 8f
    ldr x0, [x19, #8]
    TLDG x1, T_req_path
    TLDG x2, T_req_path_len
    bl _routing_route_match_uri
    cbz x0, 5f
    ldr x0, [x19]
    bl _http_request_method_is
    cbnz x0, 7f
    // GET routes also answer HEAD
    TLDG x9, T_req_is_head
    cbz x9, 4f
    ldr x0, [x19]
    LSTR x1, "GET"
    bl _core_str_cmp_eq
    cbnz x0, 7f
4:  mov x20, #1
5:  add x19, x19, #ROUTE_SIZE
    b 1b
7:  TSTG x19, T_current_route, x9
    TLA x21, T_route_params           // decode captured values
    TLDG x22, T_route_param_count
71: cbz x22, 72f
    ldp x0, x1, [x21, #16]
    bl _core_url_decode_path
    stp x0, x1, [x21, #16]
    add x21, x21, #32
    sub x22, x22, #1
    b 71b
72: mov x0, x19
    mov x1, #0
    LEAVE
8:  mov x0, #0
    mov x1, x20
    LEAVE

// (ptr, len) _routing_route_param(name_cstr) — $request->route('slug')
FN _routing_route_param
    ENTER
    mov x19, x0
    TLA x20, T_route_params
    TLDG x21, T_route_param_count
1:  cbz x21, 8f
    ldp x0, x1, [x20]
    mov x2, x19
    bl _core_slice_eq_cstr
    cbnz x0, 2f
    add x20, x20, #32
    sub x21, x21, #1
    b 1b
2:  ldp x0, x1, [x20, #16]
    LEAVE
8:  mov x0, #0
    mov x1, #0
    LEAVE

// void _routing_router_dispatch(entry) — calls the controller action with route
// parameters as (ptr,len) argument pairs: show($slug) => x0=ptr, x1=len
FN _routing_router_dispatch
    ENTER
    ldr x19, [x0, #16]
    TLA x9, T_route_params
    ldp x0, x1, [x9, #16]
    ldp x2, x3, [x9, #48]
    ldp x4, x5, [x9, #80]
    ldp x6, x7, [x9, #112]
    blr x19
    LEAVE

// void _routing_routes_print() — `anvil route:list`
FN _routing_routes_print
    ENTER
    LSTR x0, "\n"
    bl _core_print_cstr
    REG_BOUNDS x19, x25, routes
    mov x20, #0
1:  cmp x19, x25
    b.hs 8f
    ldr x21, [x19]
    add x20, x20, #1
    LSTR x0, "  \033[33m"
    bl _core_print_cstr
    mov x0, x21
    LSTR x1, "GET"
    bl _core_str_cmp_eq
    cbz x0, 2f
    LSTR x0, "GET|HEAD  "
    bl _core_print_cstr
    b 3f
2:  mov x0, x21
    bl _core_print_cstr
    mov x0, x21
    bl _core_str_len
    mov x22, #10
    sub x22, x22, x0
    bl 50f
3:  LSTR x0, "\033[0m"
    bl _core_print_cstr
    ldr x0, [x19, #8]
    bl _core_print_cstr
    ldr x0, [x19, #8]
    bl _core_str_len
    mov x23, x0
    // dots
    ldr x0, [x19, #32]
    bl _core_str_len
    mov x24, x0
    ldr x0, [x19, #24]
    bl _core_str_len
    add x24, x24, x0
    mov x22, #64
    sub x22, x22, x23
    sub x22, x22, x24
    LSTR x0, " \033[90m"
    bl _core_print_cstr
4:  cmp x22, #1
    b.lt 5f
    LSTR x0, "."
    bl _core_print_cstr
    sub x22, x22, #1
    b 4b
5:  LSTR x0, "\033[0m "
    bl _core_print_cstr
    ldr x0, [x19, #32]
    ldrb w9, [x0]
    cbz w9, 6f
    bl _core_print_cstr
    LSTR x0, " \033[90m›\033[0m "
    bl _core_print_cstr
6:  ldr x0, [x19, #24]
    bl _core_print_cstr
    LSTR x0, "\n"
    bl _core_print_cstr
    add x19, x19, #ROUTE_SIZE
    b 1b
8:  LSTR x0, "\n                                                        \033[34mShowing ["
    bl _core_print_cstr
    mov x0, x20
    bl _core_print_uint
    LSTR x0, "] routes\033[0m\n\n"
    bl _core_print_cstr
    LEAVE
    // pad helper: prints x22 spaces (clobbers x22, x0)
50: stp x29, x30, [sp, #-16]!
51: cmp x22, #1
    b.lt 52f
    LSTR x0, " "
    bl _core_print_cstr
    sub x22, x22, #1
    b 51b
52: ldp x29, x30, [sp], #16
    ret

// int _routing_cmd_route_list(argc, argv) — `anvil route:list` (Routing/registry.s)
FN _routing_cmd_route_list
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _routing_routes_print
    mov x0, #0
    ldp x29, x30, [sp], #16
    ret

// (handled, method_mismatch) _routing_router_handle() — the HOOK_DISPATCH slot: match
// the request, run the route's middleware (MW_WEB: the session, CSRF), call
// the controller. Unmatched: 0, and whether the URI matched another method.
FN _routing_router_handle
    ENTER
    bl _routing_router_match
    cbz x0, 9f                      // x1: method mismatch
    mov x19, x0
    mov x0, #MW_WEB
    bl _http_middleware_run              // Http/Middleware
    cbnz x0, 8f                     // the middleware answered
    mov x0, x19
    bl _routing_router_dispatch
8:  mov x0, #1
    mov x1, #0
9:  LEAVE

// void _routing_router_reset(mode) — HOOK_REQUEST_START: no route matched yet
FN _routing_router_reset
    cmp x0, #REQ_RECOVER
    b.eq 9f
    TSTG xzr, T_route_param_count, x9
    TSTG xzr, T_current_route, x9
9:  ret

// HOOK_BOOT: the routes registry by order, then declaration order (stable)
FN _routing_routes_boot
    REG_BOUNDS x0, x1, routes
    mov x2, #ROUTE_SIZE
    mov x3, #RT_ORDER
    b _core_reg_sort

// int _routing_route_count() — how many routes the app registered
FN _routing_route_count
    REG_BOUNDS x9, x10, routes
    sub x10, x10, x9
    mov x11, #ROUTE_SIZE
    udiv x0, x10, x11
    ret
