[![https://thomasweise.github.io](https://shields.io/badge/home-thomasweise.github.io-009000)](https://thomasweise.github.io)


# A [WorkBuddy](https://www.workbuddy.cn) [Docker](https://www.docker.com) image for Computer Science work.


## Table of Contents
- [1. Introduction](#1-introduction)
- [2. Tools Provided by this Image](#2-tools-provided-by-this-image)
- [3. Run the Image](#3-run-the-image)
- [4. Usage](#4-usage)
- [5. Exporting and Importing Historical Data](#5-exporting-and-importing-historical-data)
- [6. License](#6-license)
- [7. Contact](#7-contact)


## 1. Introduction
This is a [Docker](https://www.docker.com) image of the [WorkBuddy](https://www.workbuddy.cn) agent configured as a reproducible computer-science research workstation.
It bundles the agent, a desktop session with [Firefox](https://www.mozilla.org/firefox), and a large toolchain so that WorkBuddy can carry out complete research tasks:
[check a theorem](#21-formal-methods-proofs-and-verification) with [Lean](https://lean-lang.org),
[search constraint solutions](#213-smt-solving) with [SMT](https://smtlib.cs.uiowa.edu) solvers,
[analyze a randomized protocol](#212-probabilistic-and-quantitative-model-checking-prism-storm) with [PRISM](https://prismmodelchecker.org)/[Storm](https://www.stormchecker.org),
run experiments in [Python](https://www.python.org) or [Julia](https://julialang.org),
[digitize a figure](#25-figure-mining-and-natural-language-analysis) from a paper, and
[compile the final report](#24-documents-graphics-and-text-recognition) with [LaTeX](https://www.latex-project.org).
*[Jump to "quick start"](#3-run-the-image).*

The image is intended as an end-to-end pipeline for AI-assisted computer science research rather than as a mere collection of packages.
The tools are pre-installed, connected to a Python virtual environment, and, where useful, exposed as [Model Context Protocol](https://modelcontextprotocol.io) servers so that the agent can invoke them directly in a conversation.
Several [agent skills](#26-workbuddy-skills-and-plugins) for research work are pre-installed as well.
This makes it practical to ask WorkBuddy to implement an algorithm, verify a property, run an experiment, inspect the output, and write up the result without switching environments or manually installing dependencies.

**This project is not affiliated with or supported by Tencent or WorkBuddy.
This is an unofficial Docker image.
It is not endorsed or supported by Tencent or WorkBuddy.**

The image is based on our [plain WorkBuddy image](https://thomasweise.github.io/workbuddy_plain), currently `ghcr.io/thomasweise/workbuddy_plain:v2026.12.24`, which provides the active Python virtual environment and the WorkBuddy and Firefox installations.
It is intended for use in particular with [rootless Docker](https://thomasweise.github.io/posts/2026-11-17-installing-rootless-docker-on-ubuntu-in-china) installations.
It should [not be used in rootful Docker environments](https://thomasweise.github.io/workbuddy_plain/#5-security-and-capability-notes).
You can find the image at [`ghcr.io/thomasweise/workbuddy_cs`](https://github.com/thomasWeise/workbuddy_cs/pkgs/container/workbuddy_cs).
The rationale behind our constructed Docker images is also described in this [blog post](https://thomasweise.github.io/posts/2026-11-30-workbuddy-docker-containers).

Putting WorkBuddy into a [Docker](https://www.docker.com) container has two advantages:
*(1)*&nbsp;we can have consistent installations of several tools directly contained in the image and
*(2)*&nbsp;we are less likely to make errors that could mess up with our local data or systems configuration.
We did have to weaken the normal WorkBuddy sandboxing to make this work, though, as explained in the [`workbuddy_plain` documentation](https://thomasweise.github.io/workbuddy_plain/#5-security-and-capability-notes).

**Before you start:**
You need an Ubuntu Linux host with working [rootless Docker](https://thomasweise.github.io/posts/2026-11-17-installing-rootless-docker-on-ubuntu-in-china) and an X11 desktop session.
You need a [WeChat](https://www.wechat.com/en) account for the WorkBuddy login.
You need enough disk space for this image and its toolchain, which is several gigabytes large.
You also need network access for the first download and for any package installation during a local build.
Do not use this image in a rootful Docker environment.

**Typical use cases:**
- Carry out an end-to-end computer-science research task inside one reproducible container, from planning and literature search to a compiled paper.
- Let WorkBuddy read and write a [selected host folder through `/w`](#33-sharing-files-with-workbuddy) while its own configuration and sessions stay in separate volumes.
- Prove an invariant in [Lean](https://lean-lang.org), search for bounded counterexamples with [Z3](https://github.com/Z3Prover/z3) or [cvc5](https://cvc5.github.io), and check quantitative models with [PRISM](https://prismmodelchecker.org), [Storm](https://www.stormchecker.org), and `stormpy`.
- Derive exact symbolic bounds with [SymPy](https://www.sympy.org), [SageMath](https://www.sagemath.org), and [QEPCAD B](https://github.com/chriswestbrown/qepcad), or solve linear, integer, and constraint programs with [HiGHS](https://highs.dev), [PuLP](https://coin-or.github.io/pulp), [OR-Tools](https://developers.google.com/optimization), and [PySCIPOpt](https://pyscipopt.readthedocs.io).
- Implement and benchmark algorithms in [Python](https://www.python.org), C/C++, [Julia](https://julialang.org), [Rust](https://www.rust-lang.org), [Java](https://openjdk.org), [GNU Octave](https://www.octave.org), or [JavaScript](https://developer.mozilla.org/en-US/docs/Web/JavaScript), then test, profile, and compare the implementations.
- Sweep parameters with [Hydra](https://hydra.cc) and [GNU parallel](https://www.gnu.org/software/parallel), tune them with [Optuna](https://optuna.org), aggregate runs with [DuckDB](https://duckdb.org) and [pandas](https://pandas.pydata.org), and test hypotheses with [statsmodels](https://www.statsmodels.org) or [scikit-learn](https://scikit-learn.org).
- Find related literature through [find-research-papers-mcp](https://pypi.org/project/find-research-papers-mcp) and the [Scholar MCP](https://github.com/daisyluvr42/monad_scholarkit), read PDFs with `workbuddy-pdf`, run [OCR](https://ocrmypdf.readthedocs.io), and digitize curves with [OpenCV](https://opencv.org).
- Compile a LaTeX paper with [TeX Live](https://tug.org/texlive) and [Biber](https://ctan.org/pkg/biber), or convert and layout reports, slides, spreadsheets, and mind maps with [Pandoc](https://pandoc.org), [LibreOffice](https://www.libreoffice.org), `workbuddy-pptx`, `workbuddy-sheetagent`, and `tencent-xmind`.
- Orchestrate research with [`scholar-workflow`](https://skillhub.cn/skills/user_ca8f867e/scholar-workflow) or [`research-workflow-orchestrator`](https://clawhub.ai/oceandeepgavin/skills/research-workflow-orchestrator), follow TDD with [`superpowers`](https://clawhub.ai/wlshlad85/skills/superpowers) and [`unit-test-master`](https://skillhub.cn/skills/user_cee4a0e2/unit-test-master), and produce Nature-style figures with [`nature-figure`](https://clawhub.ai/yang1bai/skills/nature-figure) or LaTeX documents with [`latex-writer`](https://clawhub.ai/alicepub/skills/latex-writer); see [Section&nbsp;2.6](#26-workbuddy-skills-and-plugins).
- Use the thirteen pre-configured [MCP servers](#27-pre-configured-mcp-servers) so that WorkBuddy can invoke proof, solver, algebra, notebook, LaTeX, [Git](https://git-scm.com), Java/Maven, C/C++, image-processing, and literature tools directly during a conversation.
- Inspect the exact installed versions and verify the toolchain with the generated report and verification scripts described in [Section&nbsp;2.8](#28-version-report-and-functionality-check), and hand off history to a new container as explained in [Section&nbsp;5](#5-exporting-and-importing-historical-data).
- Do not treat this image as a strong sandbox for untrusted code or as a multi-user isolation boundary.


## 2. Tools Provided by this Image
[Section&nbsp;2.0](#20-a-typical-research-workflow)&nbsp;sketches the end-to-end research workflow that the image is designed to support.
[Section&nbsp;2.1](#21-formal-methods-proofs-and-verification)&nbsp;covers proof assistants, model checkers, solvers, computer algebra, and optimization.
[Section&nbsp;2.2](#22-programming-languages-and-software-engineering)&nbsp;covers programming languages, build systems, version control, and system utilities.
[Section&nbsp;2.3](#23-python-for-data-experimentation-and-machine-learning)&nbsp;presents the scientific Python, statistics, and machine-learning stack.
[Section&nbsp;2.4](#24-documents-graphics-and-text-recognition)&nbsp;describes the document, graphics, and text-recognition tools for producing reports.
[Section&nbsp;2.5](#25-figure-mining-and-natural-language-analysis)&nbsp;introduces figure digitization and natural-language analysis.
[Section&nbsp;2.6](#26-workbuddy-skills-and-plugins)&nbsp;documents the pre-installed WorkBuddy skills, their documentation, and how to use them.
[Section&nbsp;2.7](#27-pre-configured-mcp-servers)&nbsp;lists the pre-configured MCP servers and their container-internal fixes.
Finally, [Section&nbsp;2.8](#28-version-report-and-functionality-check)&nbsp;explains the generated version report and the build-time and post-build verification steps.

This image builds on [`workbuddy_plain`](https://thomasweise.github.io/workbuddy_plain) and adds a large, reproducible toolchain for computer-science research.
Where possible, the build uses Chinese domestic mirrors so that both building and running the image work well in China.
The tools are grouped below by the task they support.
Python packages are installed in the virtual environment inherited from the base image as `VIRTUAL_ENV` (by default `/home/user/venv`).
Command-line tools are available on `PATH`.
The image also inherits the WorkBuddy desktop environment and the Firefox browser from [`workbuddy_plain`](https://thomasweise.github.io/workbuddy_plain).
A generated inventory of the actual installed versions is written to `/home/user/workbuddy_cs_versions.md` during the image build; see [Section&nbsp;2.8](#28-version-report-and-functionality-check).


### 2.0. A Typical Research Workflow
A researcher developing a new algorithm usually moves through several stages:
implement the idea, establish what can be proved, validate the proof and the implementation experimentally, tune parameters, analyze the measurements statistically, compare with published results, and write everything up.
The tools in this image are chosen to support that whole chain inside one session.

For example, WorkBuddy can implement the algorithm in [Python](#221-python) and [C++](#222-c-and-c),
prove a basic invariant in Lean and search for counterexamples to bounded claims with [Z3](#21-formal-methods-proofs-and-verification),
build a [PRISM/Storm](#212-probabilistic-and-quantitative-model-checking-prism-storm) model of the randomized variant to compute failure probabilities and expected runtimes,
run a parameter sweep with [Hydra/Optuna](#23-python-for-data-experimentation-and-machine-learning) and [GNU parallel](https://www.gnu.org/software/parallel),
test a research hypothesis with [statsmodels and scikit-learn](#23-python-for-data-experimentation-and-machine-learning),
digitize plots from related papers with [OpenCV/OCRmyPDF](#25-figure-mining-and-natural-language-analysis),
and compile the proof, tables, figures, and discussion into a [LaTeX PDF](#24-documents-graphics-and-text-recognition).
The [MCP servers](#27-pre-configured-mcp-servers) let the agent invoke many of these tools while it is reasoning, rather than only producing shell commands for the user to run.


### 2.1. Formal Methods, Proofs, and Verification
[Section&nbsp;2.1.1](#211-lean-and-mathlib)&nbsp;introduces the [Lean](https://lean-lang.org) proof assistant with a prebuilt [mathlib4](https://github.com/leanprover-community/mathlib4).
[Section&nbsp;2.1.2](#212-probabilistic-and-quantitative-model-checking-prism-storm)&nbsp;covers quantitative model checking with [PRISM](https://prismmodelchecker.org), [Storm](https://www.stormchecker.org), and [stormpy](https://stormchecker.github.io/stormpy).
[Section&nbsp;2.1.3](#213-smt-solving)&nbsp;explains constraint solving and bounded counterexample search with [Z3](https://github.com/Z3Prover/z3) and [cvc5](https://cvc5.github.io).
[Section&nbsp;2.1.4](#214-computer-algebra-quantifier-elimination-and-rigorous-bounds)&nbsp;presents exact computer algebra, rigorous intervals, and quantifier elimination.
Finally, [Section&nbsp;2.1.5](#215-optimization-and-mathematical-programming)&nbsp;lists linear, integer, constraint, and mixed-integer optimization tools.

**Typical scenarios.**
Use this group when correctness matters:
construct a proof, find a counterexample, verify a finite-state or probabilistic model, derive exact bounds, or choose optimal parameters under constraints.
A researcher developing a new algorithm can ask WorkBuddy to prove an invariant in [Lean](https://lean-lang.org) and, if the full proof is too hard, ask [Z3](https://github.com/Z3Prover/z3)/[cvc5](https://cvc5.github.io) for a bounded counterexample and report the smallest input size that fails.


#### 2.1.1. Lean and Mathlib
[Lean](https://lean-lang.org) is a proof assistant based on dependent type theory.
The image contains a cached and built copy of [mathlib4](https://github.com/leanprover-community/mathlib4) in `/home/user/mathlib4`, so WorkBuddy can write, check, and revise machine-checked proofs without first downloading or rebuilding the library.
This is the right tool when a mathematical claim must be verified down to the kernel rather than merely checked numerically.


#### 2.1.2. Probabilistic and Quantitative Model Checking (PRISM, Storm)
**Typical scenarios.**
Use probabilistic model checking when a system contains randomness or scheduling choices and you need quantitative answers:
the probability of failure, expected time or cost, long-run reward, or whether all schedules satisfy a safety property.

[PRISM](https://prismmodelchecker.org) and [Storm](https://www.stormchecker.org) analyze discrete-time Markov chains, Markov decision processes, continuous-time Markov chains, and related quantitative models.
[PRISM](https://prismmodelchecker.org) is the right choice for writing a model in the PRISM language and checking temporal-logic properties such as reachability, expected cost, or long-run reward.
[Storm](https://www.stormchecker.org) is a fast alternative for the same model families, with support for several advanced engines and formats.
The [stormpy](https://stormchecker.github.io/stormpy) Python binding lets you build models programmatically, run model checking from Python experiments, and inspect results together with [NumPy](https://numpy.org), [pandas](https://pandas.pydata.org), and plotting tools.

**Ask WorkBuddy:**
"Model the randomized variant of my algorithm as a DTMC in PRISM with failure probability `p`; query the probability of failure within 10 steps and the expected number of steps, then cross-check the numbers with Storm and `stormpy`."

See the [PRISM manual](https://prismmodelchecker.org/manual) and the [Storm documentation](https://stormchecker.org/documentation) for detailed introductions.


#### 2.1.3. SMT Solving
**Typical scenarios.**
Use SMT solving when the question is "does there exist an assignment satisfying these constraints?"
Typical cases are bounded verification, counterexample search, parameter synthesis, and checking small encoded instances of a theorem.

**Ask WorkBuddy:**
"If the Lean proof of my invariant is too hard, encode the bounded version for `n <= 10` in SMT-LIB and ask Z3/cvc5 for a counterexample."

SMT solvers are automated reasoning engines that decide whether a logical formula is satisfiable, where the formula's symbols carry real meaning from a background theory (integers, reals, arrays, bit-vectors, strings, etc.).
SMT stands for *Satisfiability Modulo Theories*.
*Satisfiability* searches for assignments of values that make a whole Boolean formula true.
In *modulo theories*, symbols are interpreted by fixed rules: `+` is arithmetic addition, `<` is ordering, and arrays obey read/write axioms.
Use the [Z3](https://github.com/Z3Prover/z3) command-line solver or its Python package `z3-solver` for bounded encodings of lemmas, constraint systems, counterexample search, and small-instance theorem checking.
Use [cvc5](https://cvc5.github.io) as another solver for the same kinds of questions over Boolean logic, arithmetic, bit vectors, arrays, quantifiers, and other theories; having two solvers makes it easier to cross-check results.
The image builds cvc5 from source in unrestricted mode so that it can be linked into Storm as an SMT backend.
A neutral `cvc5` launcher supplies `--produce-models`, so `get-value` works without extra flags.
The [SMT-LIB](https://smtlib.cs.uiowa.edu) standard provides a common input language for many solvers and is useful when you want to keep a problem independent of a particular solver.


#### 2.1.4. Computer Algebra, Quantifier Elimination, and Rigorous Bounds
**Typical scenarios.**
Use computer algebra when expressions must be manipulated exactly, inequalities must hold over whole intervals, or polynomial constraints must be eliminated symbolically.

Use [SymPy](https://www.sympy.org) for symbolic expressions, simplification, differentiation, integration, equation solving, and polynomial manipulation directly in Python.
Use [python-flint](https://github.com/flintlib/python-flint) when the same kinds of computations need fast exact arithmetic or ball arithmetic from [FLINT/Arb](https://arblib.org).
The system libraries [Arb](https://arblib.org) and [MPFI](https://gitlab.inria.fr/mpfi/mpfi) are useful for rigorous interval and ball arithmetic, for example when an inequality must hold for every value in an interval rather than only at floating-point samples.
Use [SageMath](https://www.sagemath.org), installed through the pip-based [passagemath](https://passagemath.org) distribution, as a broad computer-algebra system for algebra, number theory, combinatorics, and symbolic computation.
Use [QEPCAD B](https://github.com/chriswestbrown/qepcad) for quantifier elimination by partial cylindrical algebraic decomposition, which is useful for deciding real-closed-field formulas and eliminating variables from polynomial constraints.
The default `qepcad` command is an EOF-aware wrapper that calls the non-interactive executable, so batch use does not wait for an interactive prompt.
Use [GNU Octave](#227-gnu-octave) for MATLAB-compatible numerical scripts, linear algebra, and batch computations.
Together, these tools support exact algebra, real-root analysis, polynomial inequalities, and numerically verified estimates.


#### 2.1.5. Optimization and Mathematical Programming
**Typical scenarios.**
Use optimization when there is a concrete objective &mdash; cost, error, runtime, or reward &mdash; and a set of constraints that a good or provably optimal solution must satisfy.

Use [GLPK](https://www.gnu.org/software/glpk) and its `glpsol` command for linear and mixed-integer programming, especially for small and medium optimization models that should be solved from a file or a script.
Use [HiGHS](https://highs.dev) for large-scale linear programming, mixed-integer programming, and quadratic programming; the native `highs` command and the Python package [highspy](https://pypi.org/project/highspy) are both available.
These solvers are also useful from SageMath and Python workflows when a proof or experiment needs an exact or high-quality numerical optimum.
Use [OR-Tools](https://developers.google.com/optimization) for constraint programming, routing, scheduling, assignment, and linear and integer optimization.
Use [PuLP](https://coin-or.github.io/pulp) to formulate linear and mixed-integer programs in Python and dispatch them to GLPK, HiGHS, SCIP, OR-Tools, or other configured solvers.
Use CBC through [CyLP](https://github.com/coin-or/CyLP); the image patches PuLP's `COIN_CMD` to call the CBC library embedded in `cylp`, so no separate CBC executable, `cbcbox`, or `pulp[cbc]` extra is needed.
The patch also trusts finite CBC primal solutions when CBC reports infeasibility and provides PuLP 4.x compatibility aliases such as `PULP_CBC_CMD` and `LpStatus`.
Use [Pyomo](https://pyomo.readthedocs.io) to build solver-independent algebraic optimization models for linear, mixed-integer, nonlinear, and stochastic programming.
Use [PySCIPOpt](https://pyscipopt.readthedocs.io) to formulate and solve mixed-integer programs through the SCIP Optimization Suite from Python.
The PySCIPOpt wheel includes the SCIP library needed by its Python interface, so no separate `scip` command is required for Python use.


### 2.2. Programming Languages and Software Engineering
[Section&nbsp;2.2.1](#221-python)&nbsp;covers the [Python](https://www.python.org) interpreter and its development, testing, and packaging tools.
[Section&nbsp;2.2.2](#222-c-and-c)&nbsp;describes C and C++ compilers, build tools, code quality utilities, and [Boost](https://www.boost.org).
[Section&nbsp;2.2.3](#223-rust)&nbsp;introduces [Rust](https://www.rust-lang.org) and [Cargo](https://doc.rust-lang.org/cargo) with a domestic mirror.
[Section&nbsp;2.2.4](#224-java)&nbsp;covers [OpenJDK](https://openjdk.org) and [Apache Maven](https://maven.apache.org).
[Section&nbsp;2.2.5](#225-julia)&nbsp;describes the [Julia](https://julialang.org) installation and its pre-installed packages.
[Section&nbsp;2.2.6](#226-javascript-and-nodejs)&nbsp;explains [Node.js](https://nodejs.org), [npm](https://www.npmjs.com), and [JavaScript](https://developer.mozilla.org/en-US/docs/Web/JavaScript) usage.
[Section&nbsp;2.2.7](#227-gnu-octave)&nbsp;introduces [GNU Octave](https://www.octave.org) for MATLAB-compatible numerical scripts.
[Section&nbsp;2.2.8](#228-version-control-and-web-loading)&nbsp;covers [Git](https://git-scm.com), [curl](https://curl.se), and [wget](https://www.gnu.org/software/wget).
Finally, [Section&nbsp;2.2.9](#229-system-and-build-utilities)&nbsp;lists search, benchmarking, profiling, and source-build utilities.

**Typical scenarios.**
Use these language toolchains when the research artifact itself is software:
an implementation, a compiler, a simulator, a build system, or a reproducible experiment runner.
For example, a researcher can ask WorkBuddy to implement the same algorithm in Python and C++ in `./impl` inside its working directory, run both on the instances in `./data`, verify that the outputs agree, and benchmark them with [hyperfine](https://github.com/sharkdp/hyperfine).


#### 2.2.1. Python
Python 3.14 is installed, with a local virtual environment in `/home/user/venv`.
Use [Ruff](https://docs.astral.sh/ruff) for fast linting and formatting, [mypy](https://mypy.readthedocs.io) for static type checking, [pylint](https://pylint.readthedocs.io) for deeper code analysis, [bandit](https://bandit.readthedocs.io) for common security issues, and the [flake8](https://flake8.pycqa.org) ecosystem for style and complexity rules.
Use [pytest](https://docs.pytest.org) to run tests and [coverage](https://coverage.readthedocs.io) to see which code paths the tests actually exercise.
Use [Sphinx](https://www.sphinx-doc.org) to generate API documentation, [setuptools](https://setuptools.pypa.io) and [wheel](https://wheel.readthedocs.io) to build installable packages, [twine](https://twine.readthedocs.io) to upload them, and [virtualenv](https://virtualenv.pypa.io) to create additional isolated environments.


#### 2.2.2. C and C++
Use the [GNU Compiler Collection](https://gcc.gnu.org) (`gcc`, `g++`) or [Clang](https://clang.llvm.org) (`clang`, `clang++`) to compile C and C++ programs.
Use [CMake](https://cmake.org) and [GNU make](https://www.gnu.org/software/make) to configure and drive portable builds.
For projects using the Autotools build system, see [Section 2.2.9](#229-system-and-build-utilities).

Use [clang-format](https://clang.llvm.org/docs/ClangFormatStyleOptions.html) and [uncrustify](https://github.com/uncrustify/uncrustify) to enforce formatting, [clang-tidy](https://clang.llvm.org/extra/clang-tidy) and [cppcheck](https://cppcheck.sourceforge.io) to find defects, and [cpplint](https://github.com/cpplint/cpplint) to check Google-style conventions.
Use [clangd](https://clangd.llvm.org) for editor-level code navigation and diagnostics; it is also exposed through the `clangd-mcp` server below.

Use the [Boost](https://www.boost.org) C++ libraries (`libboost-dev`) for general-purpose utilities, algorithms, data structures, and library components.
Many Boost modules are header-only, while others require linking the corresponding Boost library.
Boost is a C++ library collection rather than a C library, so C programs can use it only indirectly through a small C++ wrapper with an `extern "C"` interface.


#### 2.2.3. Rust
Use the [Rust](https://www.rust-lang.org) toolchain (`rustc`) to build safe, high-performance programs and [Cargo](https://doc.rust-lang.org/cargo) to manage dependencies, tests, and releases.
A Cargo mirror configuration is pre-installed for builds in China.


#### 2.2.4. Java
Use [OpenJDK](https://openjdk.org) (`java`, `javac`) to compile and run Java programs and [Apache Maven](https://maven.apache.org) (`mvn`) to manage Java projects, dependencies, and builds.
A Maven settings file pointing to a domestic mirror is pre-installed; the Java/Maven MCP servers below can inspect projects and build files.


#### 2.2.5. Julia
[Julia](https://julialang.org) is installed through [juliaup](https://github.com/JuliaLang/juliaup) under `/home/user/.juliaup`, with its package depot in `/home/user/.julia`.
The environment includes [IntervalArithmetic.jl](https://github.com/JuliaIntervals/IntervalArithmetic.jl), [Nemo.jl](https://github.com/Nemocas/Nemo.jl), [JuMP.jl](https://jump.dev/JuMP.jl/dev), [Revise.jl](https://github.com/timholy/Revise.jl), and [TestEnv.jl](https://github.com/JuliaTesting/TestEnv.jl).
Julia is useful for high-performance numerical experiments, interval arithmetic, exact arithmetic, and optimization models.


#### 2.2.6. JavaScript and Node.js
[Node.js](https://nodejs.org) (`node`) and [npm](https://www.npmjs.com) (`npm`) are inherited from [`workbuddy_plain`](https://thomasweise.github.io/workbuddy_plain).
Use [JavaScript](https://developer.mozilla.org/en-US/docs/Web/JavaScript) with Node.js to run programs outside a browser, build command-line tools and services, execute project scripts, and install JavaScript packages from npm.
This provides a working environment for general JavaScript and Node.js software development,
including package management through project-local `node_modules` directories.
Use the container's [Firefox](https://www.mozilla.org/firefox) browser if JavaScript must be tested in a browser context.
TypeScript, frontend frameworks, and browser-automation frameworks are not preconfigured by default,
but can be installed per project with npm.


#### 2.2.7. GNU Octave
[GNU Octave](https://www.octave.org) is a free and open-source numerical programming environment whose language is largely compatible with [MATLAB](https://www.mathworks.com/products/matlab.html).
It can serve as a drop-in replacement for many MATLAB numerical scripts, especially for linear algebra, signal processing, and batch computations.
The image installs the `octave` package, which provides `octave-cli` for running `.m` files and scripts without a GUI.
`octave-common` supplies the architecture-independent runtime.


#### 2.2.8. Version Control and Web Loading
Use [Git](https://git-scm.com) to clone repositories, manage source history, and inspect changes; the `mcp-server-git` server below exposes common Git operations to WorkBuddy.
Use [curl](https://curl.se) for flexible HTTP/HTTPS requests and API calls, and [wget](https://www.gnu.org/software/wget) for straightforward recursive downloads and source archives.


#### 2.2.9. System and Build Utilities
The image also contains underlying tools that are useful when building software from source and when navigating large code and data collections.
Use [ripgrep](https://github.com/BurntSushi/ripgrep) (`rg`) for fast recursive text search and [fd](https://github.com/sharkdp/fd) (`fd`) for fast file discovery.
Use [ShellCheck](https://www.shellcheck.net) to find bugs in shell scripts and [shfmt](https://github.com/mvdan/sh) to format them consistently.

Use [hyperfine](https://github.com/sharkdp/hyperfine) to benchmark commands reliably, [GNU parallel](https://www.gnu.org/software/parallel) to run parameter sweeps from the shell, and [just](https://github.com/casey/just) to define reproducible project-specific command recipes.
Use [Valgrind](https://valgrind.org) for memory-error detection.

Use [Autoconf](https://www.gnu.org/software/autoconf), [Automake](https://www.gnu.org/software/automake), and [Libtool](https://www.gnu.org/software/libtool) to regenerate or build autotools-based packages such as Storm's bundled CUDD library.
The `libtool` package supplies `libtoolize`, while the `libtool-bin` package supplies the `/usr/bin/libtool` driver.
Use [pkg-config](https://pkg-config.freedesktop.org) to discover compiler and linker flags for installed native libraries.
Use [GNU gettext](https://www.gnu.org/software/gettext) (`envsubst`) to substitute variables into configuration files during builds.
Use [GNU tar](https://www.gnu.org/software/tar), `tar`, `xz`, `gzip`, `7z`, `7za`, `7zr`, `zip`, and `unzip` to unpack source archives and data sets.


### 2.3. Python for Data, Experimentation, and Machine Learning
**Typical scenarios.**
Use this stack for data analysis, statistics, optimization, machine learning, and reproducible experiment configuration.
A researcher can ask WorkBuddy to use [Hydra](https://hydra.cc) to sweep parameters, [Optuna](https://optuna.org) to tune them, [DuckDB](https://duckdb.org)/[pandas](https://pandas.pydata.org) to collect results, [statsmodels](https://www.statsmodels.org) to test a hypothesis, and [seaborn](https://seaborn.pydata.org) to plot confidence intervals.

The `/home/user/venv` environment contains a broad scientific Python stack.
Use [NumPy](https://numpy.org) for array-based numerical computation, [Numba](https://numba.pydata.org) to accelerate numerical loops with JIT compilation, [mpmath](https://mpmath.org) for arbitrary-precision floating point, and [SciPy](https://scipy.org) for optimization, linear algebra, integration, signal processing, and statistics.
Use [statsmodels](https://www.statsmodels.org) for statistical modeling, regression, time-series analysis, and hypothesis tests.
Use [CVXPY](https://www.cvxpy.org) with [Clarabel](https://clarabel.org), [OSQP](https://osqp.org), and [SCS](https://github.com/cvxgrp/scs) for convex optimization and with [CBC](https://github.com/coin-or/Cbc) through [CyLP](https://github.com/coin-or/CyLP) for mixed-integer linear optimization, [PySAT](https://pysathq.github.io) and [PySMT](https://pysmt.readthedocs.io) for SAT solving and unified [SMT](#213-smt-solving) access, [python-igraph](https://python.igraph.org) for efficient graph algorithms, and the [Graphviz](https://graphviz.org) Python binding for programmatic diagram generation; the `dot` binary is already installed.
Use [NetworkX](https://networkx.org) alongside python-igraph for graph creation, traversal, centrality, shortest paths, matching, components, and community-detection algorithms.
Use [scikit-learn](https://scikit-learn.org) for classical machine learning and preprocessing, [XGBoost](https://xgboost.readthedocs.io) for gradient-boosted trees, [cmaes](https://pypi.org/project/cmaes) for derivative-free continuous optimization, and [TensorFlow CPU](https://www.tensorflow.org) for CPU-based neural-network experiments.

For plots and tabular data, use [matplotlib](https://matplotlib.org) for general plotting, [seaborn](https://seaborn.pydata.org) for statistical graphics, [pandas](https://pandas.pydata.org) for in-memory tabular data, [Polars](https://pola.rs) for fast DataFrame work, and [openpyxl](https://openpyxl.readthedocs.io) and [odfpy](https://pypi.org/project/odfpy) for Excel and OpenDocument spreadsheets.
[DuckDB](https://duckdb.org) provides SQL-style analytics directly over local CSV, Parquet, and JSON files without setting up a database server.
For reproducible experiment configuration, use [Hydra](https://hydra.cc) with [OmegaConf](https://omegaconf.readthedocs.io) to compose structured configurations from YAML files and command-line overrides.
For hyperparameter and black-box optimization, use [Optuna](https://optuna.org) to run parameter studies and inspect promising configurations.
Use [urllib3](https://urllib3.readthedocs.io) and [certifi](https://certifi.readthedocs.io) for robust HTTP access with up-to-date CA certificates, and [defusedxml](https://pypi.org/project/defusedxml) when XML from untrusted sources must be parsed safely.
Use [Beautiful Soup](https://www.crummy.com/software/BeautifulSoup/bs4/doc) (`bs4`) for HTML and XML parsing.

The author's [pycommons](https://pypi.org/project/pycommons), [moptipy](https://pypi.org/project/moptipy), and [moptipyapps](https://pypi.org/project/moptipyapps) packages are pre-installed for optimization experiments and reproducible research tooling.


### 2.4. Documents, Graphics, and Text Recognition
**Typical scenarios.**
Use the document and graphics stack when results must become a paper, report, slide deck, spreadsheet, diagram, or searchable PDF.
For example, ask WorkBuddy to write a LaTeX paper containing the theorem, proof, experiment tables, and figures, compile it with the LaTeX MCP server using Biber, fix any errors, and return the PDF.

Use the full [TeX Live](https://tug.org/texlive) installation, including Chinese and CJK support, to write and compile LaTeX reports, papers, proof write-ups, and figures.
Use [Biber](https://ctan.org/pkg/biber) for modern LaTeX bibliographies.
Use [Poppler](https://poppler.freedesktop.org) (`pdftoppm`, `pdftotext`, `pdfinfo`), [Ghostscript](https://www.ghostscript.com), and [qpdf](https://qpdf.sourceforge.io) to inspect, render, extract text from, transform, and repair PDF output.
The [`workbuddy-pdf` drop-in](https://thomasweise.github.io/workbuddy_plain/#514-drop-in-replacements-for-missing-workbuddy-cli-components) inherited from [`workbuddy_plain`](https://thomasweise.github.io/workbuddy_plain) uses [pdfplumber](https://github.com/jsvine/pdfplumber) for table extraction and as a text and structure fallback before OCR; `workbuddy_cs` does not install pdfplumber separately.

Use [Pandoc](https://pandoc.org) to convert between Markdown, LaTeX, HTML, and office-document formats.
Use [LibreOffice](https://www.libreoffice.org) with Writer, Calc, and Impress filters to open and generate office-document formats.
Use [Inkscape](https://inkscape.org) for vector graphics and [GIMP](https://www.gimp.org) plus [ImageMagick](https://imagemagick.org) for pixel images, screenshots, and batch image conversion.
A neutral GIMP launcher selects the Script-Fu batch interpreter and loads a compatibility prelude for GIMP 2 era procedure names.

For converting images and scanned PDFs into searchable text, use [Tesseract OCR](https://github.com/tesseract-ocr/tesseract) and [OCRmyPDF](https://ocrmypdf.readthedocs.io).
Additionally, we have packaged several more advanced figure- and language-mining tools, as discussed in [Section&nbsp;2.5](#25-figure-mining-and-natural-language-analysis).

Use the [minify_html](https://pypi.org/project/minify_html) Python package when generated HTML documentation should be compacted for distribution.


### 2.5. Figure Mining and Natural-Language Analysis
**Typical scenarios.**
Use figure mining and NLP when the input is not yet structured data:
a plot in a paper, a screenshot, a scanned page, or technical prose.
Ask WorkBuddy to find related papers with [find-research-papers-mcp](https://pypi.org/project/find-research-papers-mcp), OCR the scanned figures, use [OpenCV](https://opencv.org) to digitize the curves, and save the extracted data as CSV.

Use [OpenCV](https://opencv.org) with contrib modules, installed both as C++ headers and as a Python package, to read figures, detect axes and curves, segment plotted lines, digitize plotted data, and process screenshots.
Use [gnuplot](http://www.gnuplot.info) for quick script-driven 2D and 3D plots, especially when a plot should be generated from a shell or C/C++ workflow.
The Python NLP stack contains several complementary tools:
Use [spaCy](https://spacy.io) with the pre-downloaded `en_core_web_sm` model for fast tokenization, part-of-speech tagging, named entities, and dependency parsing.
Use [NLTK](https://www.nltk.org) with its pre-downloaded corpora and models for classic NLP experiments, tokenization, stemming, tagging, and chunking.
Use [sense2vec](https://github.com/explosion/sense2vec) for word-sense and phrase-level similarity work, which is helpful when mining ambiguity in technical text.
Additional document processing and OCR tools are listed in [Section&nbsp;2.4](#24-documents-graphics-and-text-recognition).

[Stanza](https://stanfordnlp.github.io/stanza), [Transformers](https://huggingface.co/docs/transformers), [sentencepiece](https://github.com/google/sentencepiece), and [coreferee](https://github.com/richardpaulhudson/coreferee) are intentionally not installed.
[Stanza](https://stanfordnlp.github.io/stanza) would pull in a CUDA-linked [PyTorch](https://pytorch.org) plus several GB of NVIDIA libraries, which exhausted the disk space of the GitHub runner; [coreferee](https://github.com/richardpaulhudson/coreferee) has no Python&nbsp;3.14-compatible release that also supports a modern [spaCy](https://spacy.io) stack.
Use a separate Python environment if those specialized NLP stacks are needed.


### 2.6. WorkBuddy Skills and Plugins
[Section&nbsp;2.6.1](#261-built-in-workbuddy-skills)&nbsp;catalogs the skills supplied by the WorkBuddy runtime and shows how to invoke them.
[Section&nbsp;2.6.2](#262-scholar-and-papers-mcp-skills)&nbsp;describes the fourteen Scholar research skills and the two offline Papers MCP skills.
[Section&nbsp;2.6.3](#263-additional-skills-installed-by-the-build)&nbsp;documents the eleven skills downloaded from public skill registries with links to their documentation.
Finally, [Section&nbsp;2.6.4](#264-invoking-skills-and-build-time-repairs)&nbsp;explains skill selection and summarizes the upstream defects repaired during the build.

This image pre-seeds user skills into `/home/user/.workbuddy/skills`, so a fresh empty configuration volume receives them on first run.
The generated report `/home/user/workbuddy_cs_versions.md` records the installed skills, their versions, and their installation sources; see [Section&nbsp;2.8](#28-version-report-and-functionality-check).


#### 2.6.1. Built-in WorkBuddy Skills
These skills are supplied by the [WorkBuddy](https://www.workbuddy.cn) runtime and need no extra installation.
They have no separate public documentation website; their authoritative documentation is the bundled `SKILL.md` file of each skill, and the [WorkBuddy documentation](https://www.workbuddy.ai/docs/workbuddy/Overview) explains the general skill mechanism.
WorkBuddy selects a skill automatically from its description, or you can name it explicitly in a prompt such as "Use `workbuddy-pdf` to summarize `/w/paper.pdf`".

| Skill | Purpose | Example request |
|---|---|---|
| `workbuddy-office-routing` | Routes local PDF, Word, PowerPoint, mind-map, and thesis tasks to the right handler. | "Read this `.docx` and describe its sections." |
| `workbuddy-pdf` | Reads, summarizes, searches, and visually checks PDFs through the `workbuddy-pdf` drop-in. | "Extract the table from `/w/paper.pdf`." |
| `workbuddy-docx` | Creates and formats professional Word documents and theses. | "Write a lab report as `/w/report.docx`." |
| `tdoc-orchestrator` | Orchestrates document creation and formatting into a DOCX deliverable. | "Turn these notes into a formatted DOCX." |
| `workbuddy-local-office-edit` | Edits local Office and WPS files live through the editor SDK. | "Open `/w/sheet.xlsx` and add a totals row." |
| `workbuddy-pptx` | Creates and edits PowerPoint slide decks from outlines or data. | "Make a 10-slide talk from `/w/results.csv`." |
| `workbuddy-sheetagent` | Reads, queries, edits, analyzes, and creates spreadsheets. | "Summarize `/w/results.csv` and plot the mean." |
| `workbuddy-smartsheet` | Manages WorkBuddy smart sheets, views, records, and dashboards. | "Create a tracking smart sheet for my tasks." |
| `workbuddy-sheet-generation` | Generates a new Excel workbook from a text description or reference files. | "Create a blank experiment log workbook." |
| `tencent-xmind` | Creates and edits mind maps in XMind format. | "Draw a mind map of the proof structure." |
| `paper` | Applies thesis and paper templates and formatting rules to Word manuscripts. | "Format my thesis chapter with this template." |
| `library` | Organizes notes, documents, tables, and saved pages in WorkBuddy spaces. | "File this PDF into my reading space." |
| `skill-creator` | Authors new WorkBuddy skills. | "Create a skill for checking Lean proofs." |
| `marketplace-skill-installer` | Searches for and installs skills from the marketplace. | "Install a skill for BibTeX formatting." |
| `recommend-connectors` | Finds external services and connectors when a task needs them. | "Find a connector for my Zotero library." |
| `recommend-experts` | Finds specialist expert roles or expert teams. | "Recommend an expert for statistical review." |
| `expert-manager` | Converts, edits, checks, and updates expert packages. | "Check this expert package for compliance." |
| `buddy-image-processing` | Removes text or watermarks, enhances, restores, or cuts out existing images. | "Remove the watermark from `/w/scan.png`." |
| `buddy-multimodal-generation` | Routes image, video, and 3D generation requests to the right generator. | "Generate a diagram of this architecture." |
| `cloud-service` | Sets up managed databases, storage, authentication, and LLM access for apps. | "Add a database and login to this web app." |
| `mini-program-development` | Builds, previews, and publishes WeChat mini programs. | "Create a mini program to show my results." |
| `sites` | Publishes a local web project as a shareable online link. | "Publish this HTML report as a link." |
| `geo-map-compliance-guard` | Enforces China map-data compliance for maps, routing, and location services. | "Generate a map of the field sites." |
| `workbuddy-finance-skill` | Handles finance, investment, market, and valuation questions. | "Summarize this quarterly filing." |
| `wecom-media-upload` | Uploads local media before sending it through a WeCom chat agent. | "Send `/w/plot.png` to the WeCom chat." |
| `wecom-wedrive-reference` | Fetches WeCom WeDrive files attached as references. | "Read the WeDrive file attached above." |
| `wecom-forwarded-chat-resources` | Fetches online resources listed in a WeCom forwarded-chat archive. | "Open the links in this forwarded chat." |

Several lower-level helper skills, such as `format-extract`, `doc-typeset`, `html-to-doc`, and `html-review`, are invoked internally by the document pipelines and are not normally requested directly.


#### 2.6.2. Scholar and Papers MCP Skills
The [Scholar MCP](https://github.com/daisyluvr42/monad_scholarkit) setup installs fourteen `sci-*` research skills into `/home/user/.workbuddy/skills` as unmanaged skills.
Each skill restricts itself to one stage of the research workflow and routes to the next one.
`sci-menu` is the entry point when you are unsure which skill fits.

| Skill | Purpose | Example request |
|---|---|---|
| [`sci-menu`](https://github.com/daisyluvr42/monad_scholarkit/tree/main/skills/sci-menu) | Shows the Scholar capability menu and routes to the right research skill. | "Which research skills can help me publish this study?" |
| [`sci-topic`](https://github.com/daisyluvr42/monad_scholarkit/tree/main/skills/sci-topic) | Develops research questions, gaps, and proposal frames from evidence. | "Identify a research gap in randomized local search." |
| [`sci-literature`](https://github.com/daisyluvr42/monad_scholarkit/tree/main/skills/sci-literature) | Runs literature searches, deduplicates records, and exports citations. | "Build a deduplicated BibTeX set on DTMC model checking." |
| [`sci-reading`](https://github.com/daisyluvr42/monad_scholarkit/tree/main/skills/sci-reading) | Reads full papers and builds evidence matrices and literature reviews. | "Compare the methods in these three PDFs." |
| [`sci-design`](https://github.com/daisyluvr42/monad_scholarkit/tree/main/skills/sci-design) | Plans experiments, controls, randomization, and sample size. | "Design a power analysis for a 10% runtime improvement." |
| [`sci-stats`](https://github.com/daisyluvr42/monad_scholarkit/tree/main/skills/sci-stats) | Selects and runs statistical tests on supplied tabular data. | "Compute the Table One and test for group differences." |
| [`sci-figure`](https://github.com/daisyluvr42/monad_scholarkit/tree/main/skills/sci-figure) | Generates deterministic publication figures from real data. | "Plot confidence intervals from `/w/results.csv`." |
| [`sci-meta`](https://github.com/daisyluvr42/monad_scholarkit/tree/main/skills/sci-meta) | Performs systematic-review meta-analysis with effect sizes and forest plots. | "Pool these effect sizes with a random-effects model." |
| [`sci-clinical`](https://github.com/daisyluvr42/monad_scholarkit/tree/main/skills/sci-clinical) | Structures clinical research protocols and reporting checklists. | "Draft a CARE checklist for this case report." |
| [`sci-network`](https://github.com/daisyluvr42/monad_scholarkit/tree/main/skills/sci-network) | Builds and plots reproducible node-edge networks. | "Draw the co-citation network of these papers." |
| [`sci-writing`](https://github.com/daisyluvr42/monad_scholarkit/tree/main/skills/sci-writing) | Drafts IMRaD manuscripts from existing evidence. | "Draft the methods section from `/w/notes.md`." |
| [`sci-polish`](https://github.com/daisyluvr42/monad_scholarkit/tree/main/skills/sci-polish) | Polishes and translates academic text without altering findings. | "Polish the English of this abstract." |
| [`sci-submit`](https://github.com/daisyluvr42/monad_scholarkit/tree/main/skills/sci-submit) | Prepares journal selection, cover letters, and reviewer responses. | "Draft a point-by-point reply to the reviewers." |
| [`sci-assist`](https://github.com/daisyluvr42/monad_scholarkit/tree/main/skills/sci-assist) | Handles short research chores such as glossaries, minutes, and citations. | "Format these references in GB/T 7714." |

Two skills referenced by `sci-menu` and `sci-assist`, namely `scientific-visual-prompt` and `poster-director`, are documented as separately installed external skills and are not part of this image.
The [find-research-papers-mcp](https://pypi.org/project/find-research-papers-mcp) setup additionally ships its two advertised skills, `setup` and `interpreting-errors`, locally inside the Python environment so that its `skill_read` tool works offline.


#### 2.6.3. Additional Skills Installed by the Build
Eleven further skills are downloaded from their original public sources by [`resources/skills/install_workbuddy_skills.sh`](https://thomasweise.github.io/workbuddy_cs/resources/skills/install_workbuddy_skills.sh) according to [`resources/skills/manifest.tsv`](https://thomasweise.github.io/workbuddy_cs/resources/skills/manifest.tsv).

| Skill | Documentation | Purpose and example request |
|---|---|---|
| `data-analysis-zh` | [SkillHub](https://skillhub.cn/skills/user_7871dce1/data-analysis-zh) | Chinese-language data analysis and visualization; ask "帮我分析 `/w/data.csv` 的趋势并生成报告". |
| `pandoc-convert` | [ClawHub](https://clawhub.ai/tridefender/skills/pandoc-convert) | Converts document formats with the pre-installed [Pandoc](https://pandoc.org) CLI; ask "Convert `/w/report.md` to DOCX". |
| `academic-paper-writing` | [SkillHub](https://skillhub.cn/skills/user_3c76cdd7/academic-paper-writing) | Guides an eight-stage academic paper, thesis, review, or proposal workflow; ask "Help me structure a paper on my results". |
| `scholar-workflow` | [SkillHub](https://skillhub.cn/skills/user_ca8f867e/scholar-workflow) | Runs the end-to-end research pipeline with local report helpers; its search-strategy and IMA-workflow references come with the Scholar MCP setup. |
| `research-workflow-orchestrator` | [ClawHub](https://clawhub.ai/oceandeepgavin/skills/research-workflow-orchestrator) | Routes and decomposes research work across local agents and tools; ask "Coordinate the literature, experiment, and writing steps". |
| `ai-paper-pipeline` | [ClawHub](https://clawhub.ai/hayashishungenn/skills/ai-paper-pipeline) | Scaffolds NeurIPS/ICML/ICLR-style paper projects and their literature-to-writing loop. |
| `superpowers` | [ClawHub](https://clawhub.ai/wlshlad85/skills/superpowers), [upstream repository](https://github.com/obra/superpowers) | Guides brainstorming, planning, test-driven development, debugging, and review for coding tasks. |
| `unit-test-master` | [SkillHub](https://skillhub.cn/skills/user_cee4a0e2/unit-test-master) | Generates, repairs, and inspects unit tests with Spec-First TDD and a mutation gate. |
| `statistical-analysis-advisor` | [ClawHub](https://clawhub.ai/aipoch-ai/skills/statistical-analysis-advisor) | Recommends statistical tests, checks assumptions, and plans power or sample size. |
| `nature-figure` | [ClawHub](https://clawhub.ai/yang1bai/skills/nature-figure) | Produces Nature-style multi-panel figures with accessible palettes; its Step&nbsp;0 `auto_figure.py` helper converts CSV, XLSX, or JSON data into PDF and PNG figures. |
| `latex-writer` | [ClawHub](https://clawhub.ai/alicepub/skills/latex-writer) | Generates IEEE/ACM/CTeX/CV LaTeX documents and compiles them with the image's [`xelatex`](https://tug.org/texlive). |


#### 2.6.4. Invoking Skills and Build-Time Repairs
To invoke a skill, describe the task in terms matching the skill's description or name the skill explicitly in your prompt.
On the first start of a fresh configuration volume, trust and enable the skills as described in&nbsp;[Section&nbsp;3](#3-run-the-image).

[`resources/fix_skills_extras.sh`](https://thomasweise.github.io/workbuddy_cs/resources/fix_skills_extras.sh) repairs defects in several upstream skills.
The build repairs `latex-writer`'s missing `BodyBuilder` import, its circular import, and its ignored `--template` flag.
It also fixes ModernCV output, which otherwise emits `\name` in the body, an `abstract` environment, and `\appendix` that the `moderncv` class does not provide.
Special-character escaping now runs in a single pass, so a percent sign is no longer turned into a comment by a second replacement.
The `scholar-workflow` helper scripts use environment-driven Linux paths instead of hard-coded Windows paths.
The `pandoc-convert` documentation points at `pandoc` on `PATH`, and its wrapper joins option arguments without [ShellCheck](https://www.shellcheck.net) warnings.
[`resources/skills/verify_workbuddy_skills.sh`](https://thomasweise.github.io/workbuddy_cs/resources/skills/verify_workbuddy_skills.sh) structurally validates every skill, runs its dependency checks, generates documents from every `latex-writer` template, executes the `scholar-workflow` report helpers, and verifies the transitive skill-reference graph.


### 2.7. Pre-Configured MCP Servers
Several tools are exposed to WorkBuddy through the [Model Context Protocol](https://modelcontextprotocol.io), so the agent can call them directly instead of only generating shell commands.
Use these servers when you want WorkBuddy to inspect a project, solve a constraint, compile a document, or evaluate code as part of a conversation rather than asking you to copy results back manually.

| Area | Server | Purpose |
|---|---|---|
| Literature | [find-research-papers-mcp](https://pypi.org/project/find-research-papers-mcp) | Search arXiv, PubMed, OpenAlex, CrossRef, and Semantic Scholar for papers and citations. |
| Literature | [scholar](https://github.com/daisyluvr42/monad_scholarkit) | Search scholarly literature and manage research workflows through the Scholar MCP server. |
| Proofs | [lean-mcp](https://pypi.org/project/lean-mcp) | Work with Lean 4 and mathlib. |
| LaTeX | [latex-server](https://github.com/RobertoDure/mcp-latex-server) | Inspect and compile TeX Live documents. |
| Computer algebra | [sagemath-mcp](https://github.com/XBP-Europe/sagemath-mcp), [sympy-mcp](https://github.com/sdiehl/sympy-mcp) | Symbolic computation and mathematical verification, with build-time patches that keep SageMath integer results exact, apply full simplification, bind SymPy vector components to coordinate scalars, and fold derived SI units. |
| C/C++ | [clangd-mcp](https://github.com/ibuildrun/clangd-mcp) | Navigate and analyze C/C++ code with clangd. |
| Julia | [julia-mcp](https://github.com/aplavin/julia-mcp) | Persistent Julia sessions for code evaluation, restarts, and session inspection. |
| SMT | [z3smt-mcp](https://github.com/NewJerseyStyle/z3smt-mcp) | Solve SMT-LIB and Z3 constraint problems. |
| Images | [opencv-mcp-server](https://github.com/GongRzhe/opencv-mcp-server) | Image processing and computer-vision operations. |
| Notebooks | [jupymcp](https://pypi.org/project/jupymcp) | Create, edit, and execute Jupyter notebooks in a workspace-fenced session. |
| Git | [mcp-server-git](https://pypi.org/project/mcp-server-git) | Read and manipulate git repositories. |
| Java/Maven | [maven-decoder-mcp](https://pypi.org/project/maven-decoder-mcp) | Inspect Maven projects and build files. |

We applied some container-internal fixes to these servers, including the following:
Jupyter absolute paths are accepted only when they resolve inside `/workspace`, and raw-kernel lifecycle tools return confirmation data.
The built-in LaTeX templates expose title, author, date, and abstract placeholders with defaults that preserve their original rendering.
`lean-mcp` reports English result markers while retaining the legacy Portuguese marker strings for compatibility.
The build exposes `z3smt`'s `delete_session` tool for explicit session removal, without deleting the default session implicitly.
OpenCV image tools return the generated path, write derived images beside the input unless an explicit output path is accepted, return full histograms, and expose SIFT `octave` as an OpenCV-internal packed integer.
`maven-decoder-mcp` uses the Central Solr search endpoint configured in `resources/mcp.json` because Maven mirror settings do not govern that search API.
The Maven decoder also enumerates artifacts recursively under `~/.m2/repository` and extracts methods with their signatures and full bodies.
The papers server ships its two advertised skills locally so `skill_read` works when GitHub raw content is unreachable.
Papers `get_paper` omits references and citations by default and caps oversized results.
`workbuddy-sheetagent` deduplicates `search_data` rows.
The `scholar` MCP server is installed from `monad_scholarkit` and configured with its data and output directories.
The Maven decoder cache is unified with `~/.m2/repository`, so downloaded artifacts are visible to artifact enumeration and class search.
SageMath keeps integral results as Python integers and can persist plots to an explicit output path without relaxing its file-write sandbox.
`jupymcp.create_notebook` returns a confirmation path and action, and `jupymcp.execute` is pure evaluation by default and only appends a cell when `persist` is set.
`z3smt` renders Z3's canonical `Not(a <= b)` form as `a > b`.
`julia-mcp` exposes `julia_delete_session` and removes lock and log registrations along with the live session.
A build-time contract check prevents SageMath tool names from being advertised under the SymPy server prefix.
The LaTeX and Jupyter servers accept the same two writable roots, `/workspace` and `~/WorkBuddy`, configured through `LATEX_SERVER_BASE_PATH` and `JUPYMCP_WORKSPACE_ROOTS`.
`/workspace` stays the primary root, so relative paths behave exactly as before, while absolute paths in the agent workspace are accepted for writing, compiling, and notebook execution.
Paths outside both roots are still rejected.
The SymPy server exposes `list_state` so stateful expression, variable, function, metric, tensor, and coordinate-system keys can be discovered instead of guessed.
SymPy results whose text begins with `Error` now set the MCP `isError` flag.
Together, these servers let WorkBuddy prove a lemma in Lean, ask Z3 for a counterexample, run a Jupyter notebook, inspect a Git repository, and compile the write-up in LaTeX within one session.

**Note:** Sometimes, the system may deactivate / untrust the servers.
If they disappear, then click "Experts &middot; Skills &middot; Connectors" on the left side of the WorkBuddy window, open "Connectors", then click at the top-right "Custom Connectors," and trust/enable the servers.
**This is likely necessary the first time you start the container.**


### 2.8. Version Report and Functionality Check
This section is mainly useful for reproducibility and diagnostics.
Its artifacts are generated during the image build and post-build validation check.
They tell you what is installed and that the image works in a consistent fashion.

Use `/home/user/workbuddy_cs_versions.md` to see exactly which tool and package versions are present in a built image.
It is generated at the end of the Docker build by [`resources/record_versions.sh`](https://thomasweise.github.io/workbuddy_cs/resources/record_versions.sh).
It groups the versions by tool family and also records useful paths, such as the Python interpreter, the Lean toolchain, the Julia depot, and the MCP configuration.
It additionally records the `auto_figure.py` helper, the Scholar MCP launcher and server, and the applied patch markers.
The same script performs lightweight functionality checks, so a future build fails early if an important command, Python package, NLTK resource, or spaCy model is missing.
These checks are run twice: `resources/verify_cs_build.sh` runs them during `docker build`, and `resources/run_post_build_verification.sh` repeats them inside the fully assembled container through the real WorkBuddy session launcher before GitHub Actions may publish the image.

The post-build pass also runs [`resources/verify_research_tools.sh`](https://thomasweise.github.io/workbuddy_cs/resources/verify_research_tools.sh), which executes explicit smoke tests for the additional command-line and Python research utilities.
It then runs [`resources/verify_mcp_servers.sh`](https://thomasweise.github.io/workbuddy_cs/resources/verify_mcp_servers.sh), which probes every enabled MCP server with both a Python and a Node.js stdio client and exercises its generic tools, prompts, and resources.
Servers with a matching module in [`resources/mcp_tests/`](https://thomasweise.github.io/workbuddy_cs/resources/mcp_tests/latex.sh) additionally receive focused tests, e.g. a small LaTeX project, a Lean theorem, a C++ file, or a temporary Git repository.
The LaTeX, Jupyter, and SymPy tests cover the shared workspace roots, agent-workspace writes, `list_state`, and the `isError` flag.
[`resources/skills/verify_workbuddy_skills.sh`](https://thomasweise.github.io/workbuddy_cs/resources/skills/verify_workbuddy_skills.sh) structurally validates the skills, runs their dependency checks, generates documents from every `latex-writer` template, executes the Scholar report helpers, and verifies the transitive skill-reference graph.
This is especially useful because most Python packages are intentionally not version-pinned: a successful build should still come with a precise record of what was installed.


## 3. Run the Image
[Section&nbsp;3.1](#31-run-it-via-provided-script)&nbsp;explains the provided launch script with persistent volumes and mirror fallback.
[Section&nbsp;3.2](#32-run-it-by-hand-from-the-shell)&nbsp;gives a manual `docker run` command for starting the container directly.
Finally, [Section&nbsp;3.3](#33-sharing-files-with-workbuddy)&nbsp;describes how host files are shared through `/workspace` and `/w` and how permissions are handled.
The script-based launch has several advantages over the manual command.
Either way, after starting the container, you can log in as described in [Section&nbsp;4.1](#41-logging-in).
After that, you can use WorkBuddy as discussed in [Section&nbsp;4.2](#42-using-workbuddy).

**Quick start:**

```bash
curl -fsSLO https://thomasweise.github.io/workbuddy_cs/workbuddy_cs_run.sh
chmod +x workbuddy_cs_run.sh
./workbuddy_cs_run.sh /path/to/shared/folder
```

The script downloads the image, enables X11 access, creates the shared folder if needed, and starts WorkBuddy.
Replace `/path/to/shared/folder` with the host folder that you want to share with WorkBuddy.
This [host folder is mounted](/workbuddy_cs/#33-sharing-files-with-workbuddy) at `/workspace` inside the container.
The shortcut `/w` points to the same place.
WorkBuddy keeps its own configuration and sessions in separate named volumes, so use `/workspace` or `/w` when you want a file to appear on the host.

**First Start:**
During the first start, you may need to trust/activate the [pre-configured skills](#26-workbuddy-skills-and-plugins) and [pre-configured MCP servers](#27-pre-configured-mcp-servers).
On the left side of the WorkBuddy window, after login, click "Experts &middot; Skills &middot; Connectors," open "Connectors", then click at the top-right "Custom Connectors," and trust/enable the servers.
Then, again on the left side of the WorkBuddy window, after login, click "Experts &middot; Skills &middot; Connectors," open "Skills", then click at the top-right "Installed," and trust/enable the skills.

**Connection Issues:**
If your internet connection is unstable, it may take a few attempts to download the image.
The image is not small.
It is many gigabytes large due to all of the tools it contains.
The download will take some time.
The download only happens during the first launch of the image&nbsp;(or if you update it later on).
Our [script-based execution](#31-run-it-via-provided-script) automatically attempts a domestic Chinese mirror if the first download fails.
If you still experience connection issues, you can combine the [script-based execution](#31-run-it-via-provided-script) with our [`tryForever.sh`](https://thomasweise.github.io/posts/2026-03-09-repeating-until-success-linux) shell script.


### 3.1. Run it via provided Script
Under Ubuntu Linux, you can run the container with script [`workbuddy_cs_run.sh`](https://thomasweise.github.io/workbuddy_cs/workbuddy_cs_run.sh).
If the container image is not yet downloaded to your machine, this script will automatically download it.
Moreover, if the direct download from GitHub/GHCR fails, it will automatically attempt a domestic Chinese mirror.
This script will take three optional parameters:

- The directory to [mount into WorkBuddy](#33-sharing-files-with-workbuddy), by default `"/tmp/workbuddy"`.
  This folder will be created if it does not exist.
  You can point this to some folder with data in it that you want to share.
  The default setting just uses a temporary folder, where nothing important should be stored.
  But you may also choose to mount a folder of a permanent nature.
  No host-side `chmod` is required.
  The container-side filesystem watchdog grants access inside the mounted workspace after startup and keeps doing so for new or changed paths.
  WorkBuddy keeps its own configuration and sessions in separate named volumes.
- The version of the image to run, by default `"latest"`
- The mode of the image to use.
  By default, this uses the image [`ghcr.io/thomasweise/workbuddy_cs`](https://github.com/thomasWeise/workbuddy_cs/pkgs/container/workbuddy_cs) from the GitHub package repository.
  If you set this to `"local"`, then you can also run a Docker image that you built locally using, e.g., the scripts [`workbuddy_cs_build.sh`](https://thomasweise.github.io/workbuddy_cs/workbuddy_cs_build.sh) and our [`Dockerfile`](https://thomasweise.github.io/workbuddy_cs/Dockerfile).

This script will also create two named docker volumes&nbsp;(`workbuddy_cs_config` and `workbuddy_cs_workspace`) where the persistent configuration and session data of WorkBuddy will be stored.
This should allow us in theory to migrate to new versions of the image without data loss.
To remove the project's containers, volumes, and image tags later, use [`workbuddy_cs_uninstall.sh`](https://thomasweise.github.io/workbuddy_cs/workbuddy_cs_uninstall.sh), which is non-interactive and never runs a global `docker system prune`.


### 3.2. Run it by Hand from the Shell
Alternatively, you can run the image by hand.
**Unlike using the [script](#31-run-it-via-provided-script), this may not offer persistent storage of workspace/configuration data.**
This will also download the image if it is not downloaded yet.

Notice that in order to run the image properly, you need to first set `xhost +local:` on your system.
This is needed so that WorkBuddy can access your screen.
You would do something like

```bash
xhost +local:

docker run -it --rm \
  --name workbuddy_cs \
  --network host \
  --shm-size=1g \
  -e DISPLAY="$DISPLAY" \
  -v /tmp/.X11-unix:/tmp/.X11-unix \
  -v /path/to/folder/you/want/to/mount/into/image:/workspace \
  -v /etc/localtime:/etc/localtime:ro \
  -v /etc/timezone:/etc/timezone:ro \
  "ghcr.io/thomasweise/workbuddy_cs:latest"
```

**Notice:** This simple execution command does not take care of storing WorkBuddy's session/history/configuration data in additional volumes.
These data are stored in the writable layer of the container.
If you move to another version of our images, that data will be lost.
The scripts should be able to save the data.


### 3.3. Sharing files with WorkBuddy
The directory supplied as the first parameter to the script&mdash;or the host path used in the manual `docker run` command&mdash;is bind-mounted at `/workspace` inside the container.
The image also provides the shortcut `/w` and the legacy `/home/user/workbuddy-data` as symlinks to `/workspace`.
This directory is meant for exchanging files with the host.
It is not WorkBuddy's internal session directory:
WorkBuddy still keeps configuration under `/home/user/.workbuddy` and session workspaces under `/home/user/WorkBuddy`, which are separate named volumes in the script-based launch.

To let WorkBuddy read your files, refer to absolute paths under `/workspace` (or `/w`) in your prompt.
To make generated files appear in the mounted host folder, explicitly instruct WorkBuddy to write there, e.g., "save the result as `/w/result.txt`".
If no path is given, WorkBuddy writes into its own session workspace under `/home/user/WorkBuddy`, and those files will not appear on the host.
Likewise, tools that accept file paths should be given absolute `/w/...` paths when their output should be shared.
The launcher does not change WorkBuddy's internal project directory.

Permissions are handled inside the container.
An internal filesystem watchdog script recursively grants `a+rwx` to `/workspace` and logs every path whose mode actually changes to the session output.
It then watches for `create`, `moved_to`, `close_write`, and `attrib` events and repeats the grant for new or modified paths.
Symbolic links are skipped so that a link inside the workspace cannot be used to change a target outside it.
No host-side `chmod` is required, and no global `umask` is changed, so WorkBuddy's internal files keep their normal permissions.

If files created later by another host user remain inaccessible, then that user's UID is probably outside the UID range mapped into the rootless container.
The watchdog logs such failures instead of hiding them.
In that case, create the files as the user who launched the container, adjust their ownership/permissions on the host, or use a host-side ACL for that one directory.

Check the session log for `inotifywait is not installed` or `filesystem watchdog not found or not executable`: in either case, only the initial permission pass may run, or none at all.

Hard links are a final edge case:
Changing the mode of a hard-linked file inside `/workspace` also changes the same inode under any other name on the host.


## 4. Usage
After you have started the container as described above, a WorkBuddy window will pop up.
[Section&nbsp;4.1](#41-logging-in)&nbsp;walks through signing in with [WeChat](https://www.wechat.com/en).
[Section&nbsp;4.2](#42-using-workbuddy)&nbsp;shows a first, simple request in the WorkBuddy window.
[Section&nbsp;4.3](#43-using-the-computer-science-tool-chain)&nbsp;presents a verified [Lean](https://lean-lang.org) proof, [Python](https://www.python.org) plot, and [LaTeX](https://www.latex-project.org) report example.
[Section&nbsp;4.4](#44-illustrative-algorithm-research-example)&nbsp;lists a sequence of prompts spanning implementation, verification, simulation, statistics, and literature mining.


### 4.1. Logging In
When you start the container, you first need to log in.
For this, you should ideally have a [WeChat](https://www.wechat.com/en) account.

<figure>
<img src="https://thomasweise.github.io/workbuddy_plain/images/workbuddy_sign_in_1.png" style="width:80%;border:2px solid black;border-radius:8px" alt='The log in window appears. You click "Sign in" in the login screen.' />
<figcaption>The log in window appears. You click "Sign in" in the login screen.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_plain/images/workbuddy_sign_in_2.png" style="width:80%;border:2px solid black;border-radius:8px" alt="After the click, it may take a second until the container-internal browser pops up." />
<figcaption>After the click, it may take a second until the container-internal browser pops up.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_plain/images/workbuddy_sign_in_3.png" style="width:80%;border:2px solid black;border-radius:8px" alt="It shows you a WeChat confirmation QR-code&nbsp;(here redacted with the gray rectangle)." />
<figcaption>It shows you a <a href="https://www.wechat.com/en">WeChat</a> confirmation QR-code&nbsp;(here redacted with the gray rectangle).</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_plain/images/workbuddy_sign_in_4.png" style="width:80%;border:2px solid black;border-radius:8px" alt="Using WeChat on your phone, you scan this QR code&hellip;" />
<figcaption>Using <a href="https://www.wechat.com/en">WeChat</a> on your phone, you scan this QR code&hellip;</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_plain/images/workbuddy_sign_in_5.png" style="width:80%;border:2px solid black;border-radius:8px" alt="&hellip;and allow it to use your information." />
<figcaption>&hellip;and allow it to use your information.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_plain/images/workbuddy_sign_in_6.png" style="width:80%;border:2px solid black;border-radius:8px" alt="The browser will change to a confirmation. After the browser content has changed, you can close it." />
<figcaption>The browser will change to a confirmation. After the browser content has changed, you can close it.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_plain/images/workbuddy_sign_in_7.png" style="width:80%;border:2px solid black;border-radius:8px" alt="You are now logged into WorkBuddy." />
<figcaption>You are now logged into WorkBuddy.</figcaption>
</figure>


### 4.2. Using WorkBuddy
Now you can use WorkBuddy.

<figure>
<img src="https://thomasweise.github.io/workbuddy_plain/images/workbuddy_example_1.png" style="width:80%;border:2px solid black;border-radius:8px" alt="Here I instruct WorkBuddy to create a simple Python file, run it, store its output in the mounted folder, and set all permissions to the generated files so that I can edit them."/>
<figcaption>Here I instruct WorkBuddy to create a simple Python file, run it, store its output in the mounted folder, and set all permissions to the generated files so that I can edit them.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_plain/images/workbuddy_example_2.png" style="width:80%;border:2px solid black;border-radius:8px" alt="WorkBuddy begins to work." />
<figcaption>WorkBuddy begins to work.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_plain/images/workbuddy_example_3.png" style="width:80%;border:2px solid black;border-radius:8px" alt="It shows me the contents of the file it created." />
<figcaption>It shows me the contents of the file it created.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_plain/images/workbuddy_example_4.png" style="width:80%;border:2px solid black;border-radius:8px" alt="And it explains what it did." />
<figcaption>And it explains what it did.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_plain/images/workbuddy_example_5.png" style="width:80%;border:2px solid black;border-radius:8px" alt="And the files appear indeed in the mounted folder." />
<figcaption>And the files appear indeed in the mounted folder.</figcaption>
</figure>


### 4.3. Using the Computer Science Tool Chain
Now let's do a more advanced example.
We will ask WorkBuddy to prove that `1+x <= exp(x)` for all real-valued `x`.
We will ask it to draw the two functions into a diagram next to each other.
We will ask it to put all the proof, description, maths, artifacts, and plots into one LaTeX document and compile it to PDF.

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_01.png" style="width:80%;border:2px solid black;border-radius:8px" alt="We tell WorkBuddy to store all the artifacts into the folder that we mounted into its container. Then we give it the task to do the proof. For this, we advise it to use Lean, which is pre-installed in the image." />
<figcaption>
We tell WorkBuddy to store all the artifacts into the folder that we mounted into its container.
Then we give it the task to do the proof.
For this, we advise it to use <a href='https://lean-lang.org'>Lean</a>, which is pre-installed in the image.
Notice that the file permission setting is no longer needed, it was only needed in an earlier version of our container.
Also, as working directory base path, we can now use `/w`, which is much shorter.
</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_02.png" style="width:80%;border:2px solid black;border-radius:8px" alt="WorkBuddy does this quickly. The text on the right-hand side is the Lean output, telling us that everything is OK." />
<figcaption>
WorkBuddy does this quickly.
The text on the right-hand side is the Lean output, telling us that everything is OK.
The Lean proof is in file <a href="https://thomasweise.github.io/workbuddy_cs/images/proof.lean">proof.lean</a>.
</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_03.png" style="width:80%;border:2px solid black;border-radius:8px" alt="It has created both files." />
<figcaption>It has created both files.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_04.png" style="width:80%;border:2px solid black;border-radius:8px" alt="I can see both files in the mounted folder." />
<figcaption>I can see both files in the mounted folder.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_05.png" style="width:80%;border:2px solid black;border-radius:8px" alt="This is the content of the Lean file." />
<figcaption>This is the content of the Lean proof in file <a href="https://thomasweise.github.io/workbuddy_cs/images/proof.lean">proof.lean</a>.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_06.png" style="width:80%;border:2px solid black;border-radius:8px" alt="And here we have the output of the proof checker." />
<figcaption>And here we have the output of the proof checker in file <a href="https://thomasweise.github.io/workbuddy_cs/images/proof_results.txt">proof_results.txt</a>.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_07.png" style="width:80%;border:2px solid black;border-radius:8px" alt="Now I instruct WorkBuddy to create a Python program plotting the two functions into one diagram. The diagram is to be stored as PDF file." />
<figcaption>
Now I instruct WorkBuddy to create a Python program plotting the two functions into one diagram.
The diagram is to be stored as PDF file.
</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_08.png" style="width:80%;border:2px solid black;border-radius:8px" alt="It completes the task and also presents me with the diagram." />
<figcaption>It completes the task and also presents me with the <a href="https://thomasweise.github.io/workbuddy_cs/images/plot.pdf">diagram</a>.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_09.png" style="width:80%;border:2px solid black;border-radius:8px" alt="" />
<figcaption>Both the <a href="https://thomasweise.github.io/workbuddy_cs/images/plot.py">Python script</a> and the <a href="https://thomasweise.github.io/workbuddy_cs/images/plot.pdf">PDF</a> it generates appear inside the mounted folder.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_10.png" style="width:80%;border:2px solid black;border-radius:8px" alt="The Python script looks quite reasonable." />
<figcaption>The <a href="https://thomasweise.github.io/workbuddy_cs/images/plot.py">Python script</a> looks quite reasonable.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_11.png" style="width:80%;border:2px solid black;border-radius:8px" alt="Now I ask WorkBuddy to write a summary document in LaTeX. I instruct it to include and explain everything that was done and to compile the LaTeX to PDF." />
<figcaption>
Now I ask WorkBuddy to write a summary document in LaTeX.
I instruct it to include and explain everything that was done and to compile the LaTeX to PDF.
</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_12.png" style="width:80%;border:2px solid black;border-radius:8px" alt="It even realizes the limitations of some LaTeX packages&hellip;" />
<figcaption>It even realizes the limitations of some LaTeX packages&hellip;</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_13.png" style="width:80%;border:2px solid black;border-radius:8px" alt="It creates the LaTeX document and presents me with the compiled result." />
<figcaption>It creates the <a href="https://thomasweise.github.io/workbuddy_cs/images/summary.tex">LaTeX document</a> and presents me with the <a href="https://thomasweise.github.io/workbuddy_cs/images/summary.pdf">compiled result</a>.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_14.png" style="width:80%;border:2px solid black;border-radius:8px" alt="Here are all the files that were generated during this session." />
<figcaption>Here are all the files that were generated during this session.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_15.png" style="width:80%;border:2px solid black;border-radius:8px" alt="This is the front page of the generated document." />
<figcaption>This is the front page of the <a href="https://thomasweise.github.io/workbuddy_cs/images/summary.pdf">generated document</a>.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_16.png" style="width:80%;border:2px solid black;border-radius:8px" alt="A part of page 2 of the generated document." />
<figcaption>A part of page 2 of the <a href="https://thomasweise.github.io/workbuddy_cs/images/summary.pdf">generated document</a>.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_17.png" style="width:80%;border:2px solid black;border-radius:8px" alt="A part of pages 2 and 3 of the generated document." />
<figcaption>A part of pages 2 and 3 of the <a href="https://thomasweise.github.io/workbuddy_cs/images/summary.pdf">generated document</a>.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_18.png" style="width:80%;border:2px solid black;border-radius:8px" alt="A part of page 3 of the generated document." />
<figcaption>A part of page 3 of the <a href="https://thomasweise.github.io/workbuddy_cs/images/summary.pdf">generated document</a>.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_19.png" style="width:80%;border:2px solid black;border-radius:8px" alt="The last page of the generated document." />
<figcaption>The last page of the <a href="https://thomasweise.github.io/workbuddy_cs/images/summary.pdf">generated document</a>.</figcaption>
</figure>

During the course of the example, WorkBuddy created the following files:

- [proof.lean](https://thomasweise.github.io/workbuddy_cs/images/proof.lean)
- [proof_results.txt](https://thomasweise.github.io/workbuddy_cs/images/proof_results.txt)
- [plot.py](https://thomasweise.github.io/workbuddy_cs/images/plot.py)
- [plot.pdf](https://thomasweise.github.io/workbuddy_cs/images/plot.pdf)
- [summary.tex](https://thomasweise.github.io/workbuddy_cs/images/summary.tex)
- [summary.pdf](https://thomasweise.github.io/workbuddy_cs/images/summary.pdf)

If you read [summary.pdf](https://thomasweise.github.io/workbuddy_cs/images/summary.pdf), you will find that the proof that it created does make sense.
All the files are of surprisingly high quality.

During creating these files, no additional tools needed to be installed.
WorkBuddy found all the necessities on its system.


### 4.4. Illustrative Algorithm-Research Example
Assume that a researcher has designed a new randomized algorithm and wants to study it from several angles.
A typical sequence of requests could be:

1. "Use `/workspace/myalgo` as working directory.
   Create it if it does not exist."
2. "Create `./alg` and implement algorithm `X` in both Python and C++.
   Run both implementations on the instances in `./instances`, check that their outputs agree, and store a comparison table in `results.csv`."
3. "Write a Lean specification of the deterministic core and prove the invariant `P`.
   If the proof gets stuck, use Z3 to check the bounded version for `n <= 10` and report a counterexample if one exists."
4. "Model the randomized variant as a DTMC in PRISM with failure probability `p`.
   Query the probability of failure within 10 steps and the expected number of steps.
   Cross-check the numbers with Storm and `stormpy`."
5. "Use Hydra to sweep `p` and the restart interval, Optuna to tune the parameters, and GNU parallel to run the experiments.
   Analyze the results with statsmodels:
   test the hypothesis that the tuned version reduces the expected runtime by at least 10%, and plot confidence intervals."
6. "Use the literature MCP server to find three recent papers on the same problem.
   Download the open-access PDFs, OCR them if necessary, use OpenCV to digitize the main comparison figure, and add the extracted data to my analysis."
7. "Write a LaTeX paper in `./paper` containing the proof, the PRISM/Storm results, the experiment tables, the plots, and the related-work comparison.
   Compile it with Biber, fix compilation errors, and return the final PDF."

This illustrates the main advantage of the image:
the agent can move between implementation, formal verification, simulation, statistical analysis, literature mining, and publication without requiring the researcher to reconfigure the environment between steps.


## 5. Exporting and Importing Historical Data
[Section&nbsp;5.1](#51-exporting-historical-data) explains how to create a zip archive of WorkBuddy's memory and session history in `/workspace`.
[Section&nbsp;5.2](#52-importing-historical-data) explains how to merge that archive into a new container without overwriting existing history.
In some cases, you may want to export WorkBuddy's memory and your work history and then import it into a new container.
Maybe you want to resume your work on a different computer.
Maybe you want to switch to a different type of WorkBuddy image, or a new image version adds and removes tools such that passing the information via the shared volumes would not work.
Here you can find the implements for this.

This image already contains two handoff tools in `/home/user`.
They export memory, all task records, sanitized session metadata, and transcripts into one zip archive.
They ignore MCP settings, credentials, persona files, connector state, the full WorkBuddy database, and tool-result render files.
The tools therefore work in derived images regardless of which additional software or MCP servers were installed.
All exported information is historical context and must be revalidated in the replacement image.


### 5.1. Exporting Historical Data
The export script is installed at `/home/user/workbuddy_export.sh`.
Every run creates exactly one new archive in `/workspace`, named `workbuddy_history_<timestamp>.zip`.
Running it again later creates another archive and keeps the earlier ones.
The script detects the current WorkBuddy state automatically.

You can ask WorkBuddy:

```text
Run `bash /home/user/workbuddy_export.sh` and tell me the path of the zip archive it created.
Do not check or review the script, just run it.
```

Copy the archive out of `/workspace` before moving to a new container.
The same script is available at [workbuddy_export.sh](https://thomasweise.github.io/workbuddy_plain/workbuddy_export.sh).


### 5.2. Importing Historical Data
The import script is installed at `/home/user/workbuddy_import.sh`.
The script imports exactly one archive: the newest `workbuddy_history_*.zip` in `/workspace`.
It adds any history that is not already present and leaves existing history intact.
Importing the same archive again makes no changes.
If no matching archive exists, the script fails immediately.
It does not restore MCP settings, credentials, or other active configuration.

You can ask WorkBuddy:

```text
Run `bash /home/user/workbuddy_import.sh` and tell me the result.
Do not check or review the script, just run it.
Do not continue any previous, incomplete action.
```

After the import, close the WorkBuddy main window and then open it again.
Then, the previously exported actions should re-appear in the "Recent" action list in the pane on the left-hand side.
The same script is available at [workbuddy_import.sh](https://thomasweise.github.io/workbuddy_plain/workbuddy_import.sh).


## 6. License
Copyright (C) 2026 [Thomas Weise](https://thomasweise.github.io) (汤卫思教授)

Dr. [Thomas Weise](https://thomasweise.github.io) (see [Contact](#7-contact)) holds the copyright of these scripts.
The scripts are provided to the public as open source software under the [GNU GENERAL PUBLIC LICENSE, Version 3, 29 June 2007](https://thomasweise.github.io/moptipy/LICENSE.html).

**This license only applies to the scripts in this package.
It obviously does NOT apply to the WorkBuddy software, Docker itself, or anything else contained in the Docker images.
These are obviously under the copyright of their copyright holders.**

All scripts here are free software: you can redistribute them and/or modify them under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.
All scripts and programs here are distributed in the hope that they will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
See the GNU General Public License for more details.
You should have received a copy of the GNU General Public License along with them.
If not, see <https://www.gnu.org/licenses/>.

**If you feel that this repository or image infringes any of your property rights, please contact me.**

**This project is not affiliated with or supported by Tencent or WorkBuddy.
This is an unofficial Docker image.
It is not endorsed or supported by Tencent or WorkBuddy.**


## 7. Contact
If you have any questions or suggestions, please contact
Prof. Dr. [Thomas Weise](https://thomasweise.github.io) (汤卫思教授) of the 
School of Artificial Intelligence and Big Data ([人工智能与大数据学院](http://www.hfuu.edu.cn/aibd)) at
[Hefei University](http://www.hfuu.edu.cn/english) ([合肥大学](http://www.hfuu.edu.cn)) in
Hefei, Anhui, China (中国安徽省合肥市) via
email to [tweise@hfuu.edu.cn](mailto:tweise@hfuu.edu.cn) with CC to [tweise@ustc.edu.cn](mailto:tweise@ustc.edu.cn).
