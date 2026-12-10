# ============================================================================
#  Illuminate\Routing\Router — matches "/posts/{slug}" style URIs
#  (x86-64 port of Router.arm64.s)
#  The routes are the `routes` registry: the app's Route_get / Route_post …
#  (ingot.inc) in routes/web.s; records RT_* (ROUTE_SIZE, registry.inc),
#  sorted by order once at boot (_routing_routes_boot), so declaration order holds.
#  No routes registered: nothing matches (every request 404s).
# ============================================================================
.include "ingot.inc"

.equ MAX_PARAMS, 4

SECTION_DATA
.p2align 3
# each param: name ptr, name len, value ptr, value len

# bool _routing_route_match_uri(pattern_cstr, path, len) — fills _route_params
#   rdi pattern cursor, rsi path cursor, r8 path end, r9 params, r10 count,
#   r11 name start, rdx name len, rcx value start
FN _routing_route_match_uri
    TLA r9, T_route_params
    xor r10d, r10d                          # param count
    lea r8, [rsi + rdx]                     # path end
1:  movzx eax, byte ptr [rdi]
    test eax, eax
    jz 8f
    cmp eax, 123                            # '{'
    je 3f
    cmp rsi, r8
    jae 9f
    cmp al, byte ptr [rsi]
    jne 9f
    inc rdi
    inc rsi
    jmp 1b
3:  inc rdi
    mov r11, rdi                            # name start
4:  movzx eax, byte ptr [rdi]
    test eax, eax
    jz 9f
    cmp eax, 125                            # '}'
    je 5f
    inc rdi
    jmp 4b
5:  mov rdx, rdi
    sub rdx, r11                            # name len
    inc rdi
    mov rcx, rsi                            # value start
6:  cmp rsi, r8
    jae 7f
    cmp byte ptr [rsi], 47
    je 7f
    inc rsi
    jmp 6b
7:  cmp rsi, rcx
    je 9f                                   # empty segment never matches
    cmp r10, MAX_PARAMS
    jae 1b
    mov rax, r10
    shl rax, 5
    add rax, r9
    mov qword ptr [rax], r11
    mov qword ptr [rax + 8], rdx
    mov qword ptr [rax + 16], rcx
    mov rdx, rsi
    sub rdx, rcx
    mov qword ptr [rax + 24], rdx
    inc r10
    jmp 1b
8:  cmp rsi, r8
    jne 9f
    TSTG r10, T_route_param_count
    mov eax, 1
    ret
9:  xor eax, eax
    ret

# (entry, method_mismatch) _routing_router_match() -> rax, rdx
#   rbx route entry, r12 "saw a URI match with another method",
#   r13/r14 param decode cursor/count. Runs after method spoofing: a POST
#   form's _method field (PUT, PATCH, DELETE) becomes the request method.
FN _routing_router_match
    ENTER
    call _http_request_spoof_method
    REG_BOUNDS rbx, r15, routes
    xor r12d, r12d
1:  cmp rbx, r15
    jae 8f
    mov rdi, qword ptr [rbx + 8]
    TLDG rsi, T_req_path
    TLDG rdx, T_req_path_len
    call _routing_route_match_uri
    test rax, rax
    jz 5f
    mov rdi, qword ptr [rbx]
    call _http_request_method_is
    test rax, rax
    jnz 7f
    # GET routes also answer HEAD
    TLDG rax, T_req_is_head
    test rax, rax
    jz 4f
    mov rdi, qword ptr [rbx]
    LSTR rsi, "GET"
    call _core_str_cmp_eq
    test rax, rax
    jnz 7f
4:  mov r12d, 1
5:  add rbx, ROUTE_SIZE
    jmp 1b
7:  TSTG rbx, T_current_route
    TLA r13, T_route_params                   # decode captured values
    TLDG r14, T_route_param_count
71: test r14, r14
    jz 72f
    mov rdi, qword ptr [r13 + 16]
    mov rsi, qword ptr [r13 + 24]
    call _core_url_decode_path
    mov qword ptr [r13 + 16], rax
    mov qword ptr [r13 + 24], rdx
    add r13, 32
    dec r14
    jmp 71b
72: mov rax, rbx
    xor edx, edx
    LEAVE
8:  xor eax, eax
    mov rdx, r12
    LEAVE

# (ptr, len) _routing_route_param(name_cstr) — $request->route('slug')
FN _routing_route_param
    ENTER
    mov rbx, rdi
    TLA r12, T_route_params
    TLDG r13, T_route_param_count
1:  test r13, r13
    jz 8f
    mov rdi, qword ptr [r12]
    mov rsi, qword ptr [r12 + 8]
    mov rdx, rbx
    call _core_slice_eq_cstr
    test rax, rax
    jnz 2f
    add r12, 32
    dec r13
    jmp 1b
2:  mov rax, qword ptr [r12 + 16]
    mov rdx, qword ptr [r12 + 24]
    LEAVE
8:  xor eax, eax
    xor edx, edx
    LEAVE

# void _routing_router_dispatch(entry) — calls the controller action with route
# parameters as (ptr,len) argument pairs: show($slug) => rdi=ptr, rsi=len.
# x86-64 has six argument registers, so at most three pairs arrive this way
# (rdi:rsi, rdx:rcx, r8:r9); a 4th parameter is still reachable through
# _routing_route_param. Unused pairs are stale, as on arm64.
FN _routing_router_dispatch
    ENTER
    mov rax, qword ptr [rdi + 16]
    TLA r10, T_route_params
    mov rdi, qword ptr [r10 + 16]
    mov rsi, qword ptr [r10 + 24]
    mov rdx, qword ptr [r10 + 48]
    mov rcx, qword ptr [r10 + 56]
    mov r8, qword ptr [r10 + 80]
    mov r9, qword ptr [r10 + 88]
    call rax
    LEAVE

# void _routing_routes_print() — `anvil route:list`
#   rbx route entry, r12 route count, r13 method, r14 padding, r15 uri len,
#   [rsp] the registry's end
FN _routing_routes_print
    ENTER 16
    LSTR rdi, "\n"
    call _core_print_cstr
    REG_BOUNDS rbx, rax, routes
    mov qword ptr [rsp], rax
    xor r12d, r12d
1:  cmp rbx, qword ptr [rsp]
    jae 8f
    mov r13, qword ptr [rbx]
    inc r12
    LSTR rdi, "  \033[33m"
    call _core_print_cstr
    mov rdi, r13
    LSTR rsi, "GET"
    call _core_str_cmp_eq
    test rax, rax
    jz 2f
    LSTR rdi, "GET|HEAD  "
    call _core_print_cstr
    jmp 3f
2:  mov rdi, r13
    call _core_print_cstr
    mov rdi, r13
    call _core_str_len
    mov r14d, 10
    sub r14, rax
51: cmp r14, 1                              # pad to 10 columns
    jl 3f
    LSTR rdi, " "
    call _core_print_cstr
    dec r14
    jmp 51b
3:  LSTR rdi, "\033[0m"
    call _core_print_cstr
    mov rdi, qword ptr [rbx + 8]
    call _core_print_cstr
    mov rdi, qword ptr [rbx + 8]
    call _core_str_len
    mov r15, rax
    # dots
    mov rdi, qword ptr [rbx + 32]
    call _core_str_len
    mov r14, rax
    mov rdi, qword ptr [rbx + 24]
    call _core_str_len
    add r14, rax
    mov eax, 64
    sub rax, r15
    sub rax, r14
    mov r14, rax
    LSTR rdi, " \033[90m"
    call _core_print_cstr
4:  cmp r14, 1
    jl 5f
    LSTR rdi, "."
    call _core_print_cstr
    dec r14
    jmp 4b
5:  LSTR rdi, "\033[0m "
    call _core_print_cstr
    mov rdi, qword ptr [rbx + 32]
    cmp byte ptr [rdi], 0
    je 6f
    call _core_print_cstr
    LSTR rdi, " \033[90m›\033[0m "
    call _core_print_cstr
6:  mov rdi, qword ptr [rbx + 24]
    call _core_print_cstr
    LSTR rdi, "\n"
    call _core_print_cstr
    add rbx, ROUTE_SIZE
    jmp 1b
8:  LSTR rdi, "\n                                                        \033[34mShowing ["
    call _core_print_cstr
    mov rdi, r12
    call _core_print_uint
    LSTR rdi, "] routes\033[0m\n\n"
    call _core_print_cstr
    LEAVE

# int _routing_cmd_route_list(argc, argv) — `anvil route:list` (Routing/registry.s)
FN _routing_cmd_route_list
    push rbp
    mov rbp, rsp
    call _routing_routes_print
    xor eax, eax
    pop rbp
    ret

# (handled, method_mismatch) _routing_router_handle() — the HOOK_DISPATCH slot: match
# the request, run the route's middleware (MW_WEB: the session, CSRF), call
# the controller. Unmatched: 0, and whether the URI matched another method.
FN _routing_router_handle
    ENTER
    call _routing_router_match
    test rax, rax
    jz 9f                                   # rdx: method mismatch
    mov rbx, rax
    mov edi, MW_WEB
    call _http_middleware_run                    # Http/Middleware
    test rax, rax
    jnz 8f                                  # the middleware answered
    mov rdi, rbx
    call _routing_router_dispatch
8:  mov eax, 1
    xor edx, edx
9:  LEAVE

# void _routing_router_reset(mode) — HOOK_REQUEST_START: no route matched yet
FN _routing_router_reset
    cmp rdi, REQ_RECOVER
    je 9f
    mov qword ptr fs:[T_route_param_count], 0
    mov qword ptr fs:[T_current_route], 0
9:  ret

# HOOK_BOOT: the routes registry by order, then declaration order (stable)
FN _routing_routes_boot
    REG_BOUNDS rdi, rsi, routes
    mov edx, ROUTE_SIZE
    mov ecx, RT_ORDER
    jmp _core_reg_sort

# int _routing_route_count() — how many routes the app registered
FN _routing_route_count
    REG_BOUNDS rax, rcx, routes
    sub rcx, rax
    mov rax, rcx
    xor edx, edx
    mov ecx, ROUTE_SIZE
    div rcx
    ret
