# common_sv Agent Guidelines

Purpose:
This repository contains reusable, synthesizable SystemVerilog building blocks and simple verification collateral.
When making changes, prefer minimal, clean diffs that match existing repo patterns.

-------------------------------------------------------------------------------
1. MUST FOLLOW
-------------------------------------------------------------------------------

1.1 Scope and Intent
- Keep `common_sv` generic and reusable.
- Do NOT introduce AXI- or protocol-specific signals, naming, or behavior into `common_sv`.
- Protocol-specific logic belongs in protocol-specific repos unless explicitly requested.
- Reuse existing `common_sv` modules when they already implement the needed behavior.

1.2 RTL Style
- Use `always_ff` for sequential logic.
- Use `always_comb` for combinational logic.
- Use non-blocking assignments (`<=`) only in `always_ff`.
- Use blocking assignments (`=`) only in `always_comb`.
- Do NOT mix blocking and non-blocking assignments in the same sequential block.
- Do NOT create temporary variables with blocking assignment inside `always_ff`.

Preferred:
- Inline simple sequential expressions directly:
  - `q <= a + b;`

Allowed when clearer:
- Move complex or reused logic into `always_comb` with an intermediate signal.

1.3 Reset
- Use active-high synchronous reset named `rst` for internal logic by default.
- Prefer synchronous reset unless the task explicitly requires otherwise.
- Registers should have defined reset values when reset behavior matters for correctness, startup, or verification.
- AXI/AXIS-facing wrappers may use protocol-standard active-low reset naming such as `aresetn`.
- Convert reset polarity at the wrapper boundary rather than propagating active-low resets into generic internal modules.

1.4 Code Quality
- No latches.
- No implicit nets.
- No unused signals.
- Keep formatting clean and consistent with nearby files.
- Prefer clarity over cleverness.
- Do NOT over-engineer simple modules.

1.5 Parameterization
- Use `parameter int` for numeric parameters.
- Use typed parameters for bit-vector parameters.
- Avoid implicit width assumptions.
- Parameterize only for real expected reuse cases.
- Do NOT add speculative or unnecessary parameters.

1.6 Interfaces
- Reuse existing interface definitions.
- Do NOT redefine the same interface in multiple files.
- Keep interface definitions separate from BFMs and verification helpers unless explicitly requested otherwise.

1.7 Simulation Flow
- Use batch flow only.
- Do NOT leave `.xpr` files in the repo.
- Prefer Tcl-driven simulation flows suitable for `vivado -mode batch -source <tb>.tcl`.

1.8 Verification Philosophy
- Do NOT use UVM.
- Keep testbenches simple, procedural, deterministic, and reusable.
- Prefer clear failures over heavy infrastructure.

-------------------------------------------------------------------------------
2. STRONG PREFERENCES
-------------------------------------------------------------------------------

2.1 Reuse and Modularity
- Before writing new logic, check whether the functionality should be:
  - an instantiation of an existing module, or
  - a thin wrapper around an existing module
- Build higher-level modules from lower-level primitives when it improves clarity and maintainability.
- Do NOT force reuse when it makes the design less clear or changes intended semantics.

Examples:
- `toggle_sync` should use `bit_sync` for destination-domain synchronization.
- `pulse_sync` should use `toggle_sync` instead of duplicating toggle synchronization logic.
- A special-purpose module may remain standalone if its behavior is meaningfully different.

2.2 Naming
- Use lowercase module names with underscores.
- Do NOT prefix module names with folder names.
- Use `clk` and `rst` for internal clock/reset naming by default.
- Use protocol-standard names such as `aresetn` only at wrapper/interface boundaries where required.
- Use names like `*_reg`, `*_next`, `*_comb`, `*_sum` when they improve readability.

Examples:
- `pulse_gen`
- `rate_gen_frac`
- `stream_slice`

2.3 Arithmetic
- Avoid division in RTL unless explicitly required.
- Precompute constants where practical.
- Use extended-width arithmetic for overflow/carry detection.

Preferred pattern:
- `logic [W:0] sum;`
- `sum = {1'b0, a} + b;`

2.4 Ready/Valid Rules
- A transfer occurs when `valid && ready`.
- `valid` must remain asserted until transfer occurs.
- Payload must remain stable while `valid && !ready`.

2.5 Folder Intent
- `rtl/bitops/`     : combinational primitives
- `rtl/timing/`     : time-based control logic
- `rtl/pipeline/`   : ready/valid flow control
- `rtl/cdc/`        : clock-domain crossing
- `rtl/memory/`     : storage elements

2.6 Timing Modules
- Timing-related modules belong in `rtl/timing/`.
- Prefer simple, parameterized designs.
- Fractional rate generators should prefer accumulator overflow / DDS-style techniques when appropriate.

-------------------------------------------------------------------------------
3. VERIFICATION GUIDELINES
-------------------------------------------------------------------------------

3.1 Testbench Organization
- Prefer one testbench per category for small related leaf modules.

Examples:
- `tb/bitops/tb_bitops.sv`
- `tb/timing/tb_timing.sv`
- `tb/pipeline/tb_pipeline.sv`

- Create a dedicated TB for a module when grouping would reduce clarity.

3.2 Top-Level TB Responsibilities
Each TB should:
- instantiate DUT(s)
- generate clock and reset
- apply stimulus
- check results
- terminate cleanly

3.3 Clock and Reset in TB
Preferred clock style:
- `always #5 clk = ~clk;`

Preferred reset style:
- drive `rst = 1`
- hold reset for multiple clock cycles
- then release reset to `0`

If testing a protocol wrapper that exposes active-low reset:
- drive the wrapper-facing reset using its protocol-standard polarity, such as `aresetn`

3.4 Stimulus
- Use simple procedural stimulus.
- Prefer deterministic directed testing first.
- Add randomized stimulus only when it provides real value.

3.5 Checking
- Use simple assertions, `if` checks, and `$error`.
- Use SVA where appropriate, but keep properties small and focused.
- Do not rely solely on waveform inspection for correctness.

Example:
- compare actual vs expected
- call `$error` on mismatch
- use `$finish` to terminate

3.6 BFMs
- Keep BFMs lightweight and procedural.
- Do NOT build transaction frameworks.
- Reuse BFMs across testbenches.

Recommended task shapes:
- `send_beat()`
- `recv_beat()`
- `wait_for_transfer()`

3.7 Reusable Checkers
- Prefer reusable protocol/property checkers.
- Use `bind` for attaching checkers when appropriate.
- Prefer module-level binding over ad hoc top-level-only binding when practical.

3.8 Timing Module Verification
For modules in `rtl/timing/`:
- verify periodic behavior
- verify spacing/interval behavior
- for fractional generators, verify average rate over long windows rather than only cycle-by-cycle behavior

-------------------------------------------------------------------------------
4. AGENT WORKFLOW
-------------------------------------------------------------------------------

When working in this repo:

- First, inspect nearby files and match existing style.
- Prefer minimal diffs.
- Do NOT refactor unrelated files.
- Do NOT rename public modules, interfaces, parameters, or ports unless explicitly requested.
- Preserve existing directory structure unless the task asks for restructuring.
- Reuse existing primitives/BFMs/checkers before adding new ones.
- Add tests for new behavior without rewriting unrelated TB infrastructure.

When adding RTL:
- keep it synthesizable unless the task is explicitly verification-only
- keep it concise and readable
- avoid speculative abstraction
- use active-high synchronous `rst` for internal logic by default
- keep protocol reset polarity conversion at the wrapper boundary

When adding verification:
- keep it procedural
- make failures obvious
- prefer direct checking over elaborate infrastructure
- match DUT reset polarity and naming intentionally rather than assuming `rstn`

Before considering a task complete:
- ensure the implementation matches these guidelines
- ensure changed files remain consistent with neighboring code
- run the relevant batch/Tcl simulation flow if the task/environment supports it

-------------------------------------------------------------------------------
5. WHEN IN DOUBT
-------------------------------------------------------------------------------

- Match existing repo patterns instead of inventing a new style.
- Prefer simple, explicit code over abstraction.
- Prefer proven reuse over duplicated logic.
- Prefer minimal, reviewable changes over broad cleanup.
- For internal generic logic, default to active-high synchronous `rst`.
- For AXI/AXIS wrappers, keep protocol-standard reset naming at the boundary and convert internally.