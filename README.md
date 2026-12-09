[![https://thomasweise.github.io](https://shields.io/badge/home-thomasweise.github.io-009000)](https://thomasweise.github.io)

# A WorkBuddy Docker image for Computer Science work.

## Table of Contents

- [1. Introduction](#1-introduction)
- [2. Tools Provided by this Image](#2-tools-provided-by-this-image)
- [3. Run the Image](#3-run-the-image)
- [4. Usage](#4-usage)
- [5. License](#5-license)
- [6. Contact](#6-contact)


## 1. Introduction
This is a [Docker](https://www.docker.com) image of the [WorkBuddy](https://www.workbuddy.cn) agent with many packages for computer science work installed.
It is intended as a pipeline for using AI for computer science research.
For example, we can use [Lean](https://lean-lang.org) for mathematical proofs,
[TeX Live](https://tug.org/texlive) for writing papers in LaTeX, and
[Python&nbsp;3](https://thomasweise.github.io/programmingWithPython) with many scientific packages pre-installed for experiments.
More is explained in this [blog post](https://thomasweise.github.io/posts/2026-11-30-workbuddy-docker-containers).

**This project is not affiliated with or supported by Tencent or WorkBuddy.
This is an unofficial Docker image.
It is not endorsed or supported by Tencent or WorkBuddy.**

The image is based on our [plain WorkBuddy image](https://thomasweise.github.io/workbuddy_plain), currently `ghcr.io/thomasweise/workbuddy_plain:v2026.12.8`, which provides the user account, the active Python virtual environment, and the WorkBuddy/Firefox session.
It is intended for use in particular with [rootless Docker](https://thomasweise.github.io/posts/2026-11-17-installing-rootless-docker-on-ubuntu-in-china) installations.
It should [not be used in rootful Docker environments](https://thomasweise.github.io/workbuddy_plain/#5-security-and-capability-notes).
You can find the image at [`ghcr.io/thomasweise/workbuddy_cs`](https://github.com/thomasWeise/workbuddy_cs/pkgs/container/workbuddy_cs).

WorkBuddy normally runs in a Chrome Sandbox. 
However, here we put it *additionally* into a Docker container.
This has the two advantages that we are *(a)*&nbsp;less likely to make errors that could mess up with our local data or systems configuration and *(b)*&nbsp;can have consistent installations of several tools directly contained in the image.
(We did have to weaken the inner sandbox a little bit to make it work in a graphical environment though, as explained in the [`workbuddy_plain` documentation](https://thomasweise.github.io/workbuddy_plain/#5-security-and-capability-notes).)


## 2. Tools Provided by this Image
This image builds on [`workbuddy_plain`](https://thomasweise.github.io/workbuddy_plain) and adds a large, reproducible toolchain for computer-science research.
Where possible, the build uses Chinese domestic mirrors so that both building and running the image work well in China.
The tools are grouped below by the task they support.
Python packages are installed in the virtual environment inherited from the base image as `VIRTUAL_ENV` (by default `/home/user/venv`).
Command-line tools are available on `PATH`.
The image also inherits the WorkBuddy desktop environment and the Firefox browser from [`workbuddy_plain`](https://thomasweise.github.io/workbuddy_plain).
A generated inventory of the actual installed versions is written to `/home/user/workbuddy_cs_versions.md` during the image build; see [Section&nbsp;2.7](#27-version-report-and-functionality-check).


### 2.1. Formal Methods, Proofs, and Verification
One of the main use cases of our image is to design algorithms, to verify algorithm properties, to develop proofs and theorems and to then actually prove and validate them rigorously.
Therefore, we offer several tools for this purpose.


#### 2.1.1. Lean and Mathlib
[Lean](https://lean-lang.org) is a proof assistant based on dependent type theory.
The image contains a cached and built copy of [mathlib4](https://github.com/leanprover-community/mathlib4) in `/home/user/mathlib4`, so WorkBuddy can write, check, and revise machine-checked proofs without first downloading or rebuilding the library.
This is the right tool when a mathematical claim must be verified down to the kernel rather than merely checked numerically.


#### 2.1.2. Probabilistic Model Checking
[PRISM](https://prismmodelchecker.org) and [Storm](https://www.stormchecker.org) analyze discrete-time Markov chains, Markov decision processes, continuous-time Markov chains, and related quantitative models.
They are useful for studying randomized algorithms, protocols, reliability, expected absorption times, and reward/cost properties.
[PRISM](https://prismmodelchecker.org) is the right choice for writing a model in the PRISM language and checking temporal-logic properties such as reachability, expected cost, or long-run reward.
[Storm](https://www.stormchecker.org) is a fast alternative for the same families of discrete-time Markov chains, Markov decision processes, and continuous-time Markov chains, with support for several advanced engines and model formats.
Use them to study randomized algorithms, communication protocols, reliability, expected absorption times, and reward/cost properties.
The [stormpy](https://stormchecker.github.io/stormpy) Python binding is installed as well: use it to build models programmatically, run model checking from Python experiments, and inspect results together with NumPy, pandas, and plotting tools.
See the [PRISM manual](https://prismmodelchecker.org/manual) and the [Storm documentation](https://stormchecker.org/documentation) for detailed introductions.


#### 2.1.3. SMT Solving
SMT solvers are automated reasoning engines that decide whether a logical formula is satisfiable, where the formula's symbols carry real meaning from a background theory (integers, reals, arrays, bit-vectors, strings, etc.).
SMT stands for *Satisfiability Modulo Theories*.
*Satisfiability* searches for assignments of values that make a whole Boolean formula true.
In *modulo theories*, symbols are interpreted by fixed rules: `+` is arithmetic addition, `<` is ordering, and arrays obey read/write axioms.
Use the [Z3](https://github.com/Z3Prover/z3) command-line solver or its Python package `z3-solver` for bounded encodings of lemmas, constraint systems, counterexample search, and small-instance theorem checking.
Use [cvc5](https://cvc5.github.io) as another solver for the same kinds of questions over Boolean logic, arithmetic, bit vectors, arrays, quantifiers, and other theories; having two solvers makes it easier to cross-check results.
The image builds cvc5 from source in unrestricted mode so that it can be linked into Storm as an SMT backend.
The [SMT-LIB](https://smtlib.cs.uiowa.edu) standard provides a common input language for many solvers and is useful when you want to keep a problem independent of a particular solver.


#### 2.1.4. Computer Algebra, Quantifier Elimination, and Rigorous Bounds
Use [SymPy](https://www.sympy.org) for symbolic expressions, simplification, differentiation, integration, equation solving, and polynomial manipulation directly in Python.
Use [python-flint](https://github.com/flintlib/python-flint) when the same kinds of computations need fast exact arithmetic or ball arithmetic from [FLINT/Arb](https://arblib.org).
The system libraries [Arb](https://arblib.org) and [MPFI](https://gitlab.inria.fr/mpfi/mpfi) are useful for rigorous interval and ball arithmetic, for example when an inequality must hold for every value in an interval rather than only at floating-point samples.
Use [SageMath](https://www.sagemath.org), installed through the pip-based [passagemath](https://passagemath.org) distribution, as a broad computer-algebra system for algebra, number theory, combinatorics, and symbolic computation.
Use [QEPCAD B](https://github.com/chriswestbrown/qepcad) for quantifier elimination by partial cylindrical algebraic decomposition, which is useful for deciding real-closed-field formulas and eliminating variables from polynomial constraints.
Together, these tools support exact algebra, real-root analysis, polynomial inequalities, and numerically verified estimates.


#### 2.1.5. Optimization and Mathematical Programming
Use [GLPK](https://www.gnu.org/software/glpk) and its `glpsol` command for linear and mixed-integer programming, especially for small and medium optimization models that should be solved from a file or a script.
Use [HiGHS](https://highs.dev) for large-scale linear programming, mixed-integer programming, and quadratic programming; the native `highs` command and the Python package [highspy](https://pypi.org/project/highspy) are both available.
These solvers are also useful from SageMath and Python workflows when a proof or experiment needs an exact or high-quality numerical optimum.


### 2.2. Programming Languages and Software Engineering
Our image offers several of the most important programming languages for algorithm design, data science, and software engineering.


#### 2.2.1. Python
Python 3.14 is installed, with a local virtual environment in `/home/user/venv`.
Use [Ruff](https://docs.astral.sh/ruff) for fast linting and formatting, [mypy](https://mypy.readthedocs.io) for static type checking, [pylint](https://pylint.readthedocs.io) for deeper code analysis, [bandit](https://bandit.readthedocs.io) for common security issues, and the [flake8](https://flake8.pycqa.org) ecosystem for style and complexity rules.
Use [pytest](https://docs.pytest.org) to run tests and [coverage](https://coverage.readthedocs.io) to see which code paths the tests actually exercise.
Use [Sphinx](https://www.sphinx-doc.org) to generate API documentation, [setuptools](https://setuptools.pypa.io) and [wheel](https://wheel.readthedocs.io) to build installable packages, [twine](https://twine.readthedocs.io) to upload them, and [virtualenv](https://virtualenv.pypa.io) to create additional isolated environments.


#### 2.2.2. C and C++
Use the [GNU Compiler Collection](https://gcc.gnu.org) (`gcc`, `g++`) or [Clang](https://clang.llvm.org) (`clang`, `clang++`) to compile C and C++ programs.
Use [CMake](https://cmake.org) and [GNU make](https://www.gnu.org/software/make) to configure and drive portable builds.
For projects using the Autotools build system, see [Section 2.2.8](#228-system-and-build-utilities).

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
[Julia](https://julialang.org) is installed locally for `user` through [juliaup](https://github.com/JuliaLang/juliaup) under `/home/user/.juliaup`, with its package depot in `/home/user/.julia`.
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


#### 2.2.7. Version Control and Web Loading
Use [Git](https://git-scm.com) to clone repositories, manage source history, and inspect changes; the `mcp-server-git` server below exposes common Git operations to WorkBuddy.
Use [curl](https://curl.se) for flexible HTTP/HTTPS requests and API calls, and [wget](https://www.gnu.org/software/wget) for straightforward recursive downloads and source archives.


#### 2.2.8. System and Build Utilities
The image also contains underlying tools that are useful when building software from source and when navigating large code and data collections.
Use [ripgrep](https://github.com/BurntSushi/ripgrep) (`rg`) for fast recursive text search and [fd](https://github.com/sharkdp/fd) (`fd`) for fast file discovery.
Use [ShellCheck](https://www.shellcheck.net) to find bugs in shell scripts and [shfmt](https://github.com/mvdan/sh) to format them consistently.

Use [hyperfine](https://github.com/sharkdp/hyperfine) to benchmark commands reliably, [GNU parallel](https://www.gnu.org/software/parallel) to run parameter sweeps from the shell, and [just](https://github.com/casey/just) to define reproducible project-specific command recipes.
Use [perf](https://perf.wiki.kernel.org), [Valgrind](https://valgrind.org), and [strace](https://strace.io) for performance profiling, memory-error detection, and syscall tracing; full `perf` event collection may require matching host kernel tools and sufficient permissions.

Use [Autoconf](https://www.gnu.org/software/autoconf), [Automake](https://www.gnu.org/software/automake), and [Libtool](https://www.gnu.org/software/libtool) to regenerate or build autotools-based packages such as Storm's bundled CUDD library.
Use [pkg-config](https://pkg-config.freedesktop.org) to discover compiler and linker flags for installed native libraries.
Use [GNU gettext](https://www.gnu.org/software/gettext) (`envsubst`) to substitute variables into configuration files during builds.
Use [GNU tar](https://www.gnu.org/software/tar), `gzip`, and `xz` to unpack source archives and data sets.
Use [Ghostscript](https://www.ghostscript.com) to inspect, convert, and process PostScript and PDF files, and [qpdf](https://qpdf.sourceforge.io) for structural PDF operations such as splitting, merging, and checking PDFs.


### 2.3. Python for Data, Experimentation, and Machine Learning
The `/home/user/venv` environment contains a broad scientific Python stack.
Use [NumPy](https://numpy.org) for array-based numerical computation, [Numba](https://numba.pydata.org) to accelerate numerical loops with JIT compilation, [mpmath](https://mpmath.org) for arbitrary-precision floating point, and [SciPy](https://scipy.org) for optimization, linear algebra, integration, signal processing, and statistics.
Use [statsmodels](https://www.statsmodels.org) for statistical modeling, regression, time-series analysis, and hypothesis tests.
Use [CVXPY](https://www.cvxpy.org) with Clarabel, OSQP, and SCS for convex optimization, [PySAT](https://pysat.github.io) and [PySMT](https://pysmt.readthedocs.io) for SAT solving and unified [SMT](#213-smt-solving) access, [python-igraph](https://python.igraph.org) for efficient graph algorithms, and the [Graphviz](https://graphviz.org) Python binding for programmatic diagram generation; the `dot` binary is already installed.
Use [scikit-learn](https://scikit-learn.org) for classical machine learning and preprocessing, [XGBoost](https://xgboost.readthedocs.io) for gradient-boosted trees, [cmaes](https://pypi.org/project/cmaes) for derivative-free continuous optimization, and [TensorFlow CPU](https://www.tensorflow.org) for CPU-based neural-network experiments.

For plots and tabular data, use [matplotlib](https://matplotlib.org) for general plotting, [seaborn](https://seaborn.pydata.org) for statistical graphics, [pandas](https://pandas.pydata.org) for in-memory tabular data, [Polars](https://pola.rs) for fast DataFrame work, and [openpyxl](https://openpyxl.readthedocs.io) and [odfpy](https://pypi.org/project/odfpy) for Excel and OpenDocument spreadsheets.
Use [DuckDB](https://duckdb.org) for SQL-style analytics directly over local CSV, Parquet, and JSON files without setting up a database server.
For reproducible experiment configuration, use [Hydra](https://hydra.cc) with [OmegaConf](https://omegaconf.readthedocs.io) to compose structured configurations from YAML files and command-line overrides.
For hyperparameter and black-box optimization, use [Optuna](https://optuna.org) to run parameter studies and inspect promising configurations.
Use [urllib3](https://urllib3.readthedocs.io) and [certifi](https://certifiio.readthedocs.io) for robust HTTP access with up-to-date CA certificates, and [defusedxml](https://pypi.org/project/defusedxml) when XML from untrusted sources must be parsed safely.

The author's [pycommons](https://pypi.org/project/pycommons), [moptipy](https://pypi.org/project/moptipy), and [moptipyapps](https://pypi.org/project/moptipyapps) packages are pre-installed for optimization experiments and reproducible research tooling.


### 2.4. Documents, Graphics, and Text Recognition
Use the full [TeX Live](https://tug.org/texlive) installation, including Chinese and CJK support, to write and compile LaTeX reports, papers, proof write-ups, and figures.
Use [Biber](https://ctan.org/pkg/biber) for modern LaTeX bibliographies and [Ghostscript](https://www.ghostscript.com) plus [qpdf](https://qpdf.sourceforge.io) to inspect, transform, and repair PDF output.
Use [Pandoc](https://pandoc.org) to convert between Markdown, LaTeX, HTML, and office-document formats.
Use [LibreOffice](https://www.libreoffice.org) with Writer, Calc, and Impress filters to open and generate office-document formats.
Use [Inkscape](https://inkscape.org) for vector graphics and [GIMP](https://www.gimp.org) plus [ImageMagick](https://imagemagick.org) for pixel images, screenshots, and batch image conversion.
For converting images and scanned PDFs into searchable text, use [Tesseract OCR](https://github.com/tesseract-ocr/tesseract) and [OCRmyPDF](https://ocrmypdf.readthedocs.io).
Use [minify_html](https://pypi.org/project/minify_html) when generated HTML documentation should be compacted for distribution.


### 2.5. Figure Mining and Natural-Language Analysis
Use [OpenCV](https://opencv.org) with contrib modules, installed both as C++ headers and as a Python package, to read figures, detect axes and curves, segment plotted lines, digitize plotted data, and process screenshots.
Use [gnuplot](http://www.gnuplot.info) for quick script-driven 2D and 3D plots, especially when a plot should be generated from a shell or C/C++ workflow.
The Python NLP stack contains several complementary tools:
Use [spaCy](https://spacy.io) with the pre-downloaded `en_core_web_sm` model for fast tokenization, part-of-speech tagging, named entities, and dependency parsing.
Use [NLTK](https://www.nltk.org) with its pre-downloaded corpora and models for classic NLP experiments, tokenization, stemming, tagging, and chunking.
Use [sense2vec](https://github.com/explosion/sense2vec) for word-sense and phrase-level similarity work, which is helpful when mining ambiguity in technical text.

`stanza`, `transformers`, `sentencepiece`, and `coreferee` are intentionally not installed.
Stanza would pull in a CUDA-linked PyTorch plus several GB of NVIDIA libraries, which exhausted the disk space of the GitHub runner; `coreferee` has no Python&nbsp;3.14-compatible release that also supports a modern spaCy stack.
Use a separate Python environment if those specialized NLP stacks are needed.


### 2.6. Pre-Configured MCP Servers
Several tools are exposed to WorkBuddy through the [Model Context Protocol](https://modelcontextprotocol.io), so the agent can call them directly instead of only generating shell commands.
Use these servers when you want WorkBuddy to inspect a project, solve a constraint, compile a document, or evaluate code as part of a conversation rather than asking you to copy results back manually.

| Area | Server | Purpose |
|---|---|---|
| Literature | [find-research-papers-mcp](https://pypi.org/project/find-research-papers-mcp) | Search arXiv, PubMed, OpenAlex, CrossRef, and Semantic Scholar for papers and citations. |
| Proofs | [lean-mcp](https://pypi.org/project/lean-mcp) | Work with Lean 4 and mathlib. |
| LaTeX | [latex-server](https://github.com/RobertoDure/mcp-latex-server) | Inspect and compile TeX Live documents. |
| Computer algebra | [sagemath-mcp](https://github.com/XBP-Europe/sagemath-mcp), [sympy-mcp](https://github.com/sdiehl/sympy-mcp) | Symbolic computation and mathematical verification. |
| C/C++ | [clangd-mcp](https://github.com/ibuildrun/clangd-mcp) | Navigate and analyze C/C++ code with clangd. |
| Julia | [julia-mcp](https://github.com/aplavin/julia-mcp) | Persistent Julia sessions for code evaluation, restarts, and session inspection. |
| SMT | [z3smt-mcp](https://github.com/NewJerseyStyle/z3smt-mcp) | Solve SMT-LIB and Z3 constraint problems. |
| Images | [opencv-mcp-server](https://github.com/GongRzhe/opencv-mcp-server) | Image processing and computer-vision operations. |
| Notebooks | [jupymcp](https://pypi.org/project/jupymcp) | Create, edit, and execute Jupyter notebooks in a workspace-fenced session. |
| Git | [mcp-server-git](https://pypi.org/project/mcp-server-git) | Read and manipulate git repositories. |
| Java/Maven | [maven-decoder-mcp](https://pypi.org/project/maven-decoder-mcp) | Inspect Maven projects and build files. |

This should enable you to do lots of things out of the box.

**Note:** Sometimes, the system may deactivate / untrust the servers.
If they disappear, just click "Experts &middot; Skills &middot; Connectors," open "Connectors", then the "Custom Connectors", and trust/enable the servers again.


### 2.7. Version Report and Functionality Check
Use `/home/user/workbuddy_cs_versions.md` to see exactly which tool and package versions are present in a built image.
It is generated at the end of the Docker build by [`resources/record_versions.sh`](https://thomasweise.github.io/workbuddy_cs/resources/record_versions.sh).
It groups the versions by tool family and also records useful paths, such as the Python interpreter, the Lean toolchain, the Julia depot, and the MCP configuration.
The same script performs lightweight functionality checks, so a future build fails early if an important command, Python package, NLTK resource, or spaCy model is missing.
These checks are run twice: `resources/verify_cs_build.sh` runs them during `docker build`, and `resources/run_post_build_verification.sh` repeats them inside the fully assembled container through the real WorkBuddy session launcher before GitHub Actions may publish the image.

The post-build pass also runs [`resources/verify_research_tools.sh`](https://thomasweise.github.io/workbuddy_cs/resources/verify_research_tools.sh), which executes explicit smoke tests for the additional command-line and Python research utilities.
It then runs [`resources/verify_mcp_servers.sh`](https://thomasweise.github.io/workbuddy_cs/resources/verify_mcp_servers.sh), which probes every enabled MCP server with both a Python and a Node.js stdio client and exercises its generic tools, prompts, and resources.
Servers with a matching module in [`resources/mcp_tests/`](https://thomasweise.github.io/workbuddy_cs/resources/mcp_tests/latex.sh) additionally receive focused tests, e.g. a small LaTeX project, a Lean theorem, a C++ file, or a temporary Git repository.
This is especially useful because most Python packages are intentionally not version-pinned: a successful build should still come with a precise record of what was installed.


## 3. Run the Image
You can either run this image via the provided script or manually.
Either way, after starting the container, you can log in as described in [Section&nbsp;4.1](#41-logging-in).
After that, you can use WorkBuddy as discussed in [Section&nbsp;4.2](#42-using-workbuddy).

**Connection Issues:**
If your internet connection is unstable, it may take a few attempts to download the image.
The image is not small.
This download issue only occurs during the first launch of the image&nbsp;(or if you update it later on).
If you experience connection issues, you can combine the [script-based execution](#31-run-it-via-provided-script) with our [`tryForever.sh`](https://thomasweise.github.io/posts/2026-03-09-repeating-until-success-linux) shell script.


### 3.1. Run it via provided Script
Under Ubuntu Linux, you can run the container with script [`workbuddy_cs_run.sh`](https://thomasweise.github.io/workbuddy_cs/workbuddy_cs_run.sh).
This script will take three optional parameters:

- The directory to mount into WorkBuddy, by default `"/tmp/workbuddy"`.
  This folder will be created if it does not exist.
  You can point this to some folder with data in it that you want to share.
  The default setting just uses a temporary folder, where nothing important should be stored.
  But you may also choose to mount a folder of a permanent nature.
  This directory should have reading and writing permissions for the container.
  The easiest way to do this is to `chmod 777 directory`.
  The files created by WorkBuddy will have read permissions for you only, so you can tell it to give all files read/write permissions for everyone.
- The version of the image to run, by default `"latest"`
- The mode of the image to use.
  By default, this uses the image [`ghcr.io/thomasweise/workbuddy_cs`](https://github.com/thomasWeise/workbuddy_cs/pkgs/container/workbuddy_cs) from the GitHub package repository.
  If you set this to `"local"`, then you can also run a Docker image that you built locally using, e.g., the scripts [`workbuddy_cs_build.sh`](https://thomasweise.github.io/workbuddy_cs/workbuddy_cs_build.sh) and our [`Dockerfile`](https://thomasweise.github.io/workbuddy_cs/Dockerfile).

This script will also create two named docker volumes&nbsp;(`workbuddy_cs_config` and `workbuddy_cs_workspace`) where the persistent configuration and session data of WorkBuddy will be stored.
This should allow us in theory to migrate to new versions of the image without data loss. 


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
  -e DISPLAY=$DISPLAY \
  -v /tmp/.X11-unix:/tmp/.X11-unix \
  -v /path/to/folder/you/want/to/mount/into/image:/home/user/workbuddy-data \
  -v /etc/localtime:/etc/localtime:ro \
  -v /etc/timezone:/etc/timezone:ro \
  "ghcr.io/thomasweise/workbuddy_cs:latest"
```

**Notice:** This simple execution command does not take care of storing WorkBuddy's session/history/configuration data in additional volumes.
These data are stored in the writable layer of the container.
If you move to another version of our images, that data will be lost.
The scripts should be able to save the data.


## 4. Usage
After you have started the container as described above, a WorkBuddy window will pop up.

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
<figcaption>We tell WorkBuddy to store all the artifacts into the folder that we mounted into its container. Then we give it the task to do the proof. For this, we advise it to use <a href='https://lean-lang.org'>Lean</a>, which is pre-installed in the image.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_02.png" style="width:80%;border:2px solid black;border-radius:8px" alt="WorkBuddy does this quickly. The text on the right-hand side is the Lean output, telling us that everything is OK." />
<figcaption>WorkBuddy does this quickly. The text on the right-hand side is the Lean output, telling us that everything is OK. The Lean proof is in file <a href="https://thomasweise.github.io/workbuddy_cs/images/proof.lean">proof.lean</a>.</figcaption>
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
<figcaption>This is the content of the Lean proof in file <a href="https://thomasweise.github.io/workbuddy_cs/images/proof.lean">proof.lean</a>..</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_06.png" style="width:80%;border:2px solid black;border-radius:8px" alt="And here we have the output of the proof checker." />
<figcaption>And here we have the output of the proof checker in file <a href="https://thomasweise.github.io/workbuddy_cs/images/proof_results.txt">proof_results.txt</a>.</figcaption>
</figure>

<figure>
<img src="https://thomasweise.github.io/workbuddy_cs/images/workbuddy_cs_example_07.png" style="width:80%;border:2px solid black;border-radius:8px" alt="Now I instruct WorkBuddy to create a Python program plotting the two functions into one diagram. The diagram is to be stored as PDF file." />
<figcaption>Now I instruct WorkBuddy to create a Python program plotting the two functions into one diagram. The diagram is to be stored as PDF file.</figcaption>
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
<figcaption>Now I ask WorkBuddy to write a summary document in LaTeX. I instruct it to include and explain everything that was done and to compile the LaTeX to PDF.</figcaption>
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


## 5. License
Copyright (C) 2026  [Thomas Weise](https://thomasweise.github.io) (汤卫思教授)

Dr. [Thomas Weise](https://thomasweise.github.io) (see [Contact](#6-contact)) holds the copyright of these scripts.
The scripts are provided to the public as open source software under the [GNU GENERAL PUBLIC LICENSE, Version 3, 29 June 2007](https://thomasweise.github.io/moptipy/LICENSE.html).

**This license only applies to the scripts in this package.
It obviously does NOT apply to the WorkBuddy software, Docker itself, or anything else contained in the Docker images.
These are obviously under the copyright of their copyright holders.**

All scripts here are free software: you can redistribute them and/or modify them under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.
All scripts and programs here are distributed in the hope that they will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for more details.
You should have received a copy of the GNU General Public License along with them.
If not, see <https://www.gnu.org/licenses/>.

**If you feel that this repository or image infringes any of your property rights, please contact me.**

**This project is not affiliated with or supported by Tencent or WorkBuddy.
This is an unofficial Docker image.
It is not endorsed or supported by Tencent or WorkBuddy.**


## 6. Contact
If you have any questions or suggestions, please contact
Prof. Dr. [Thomas Weise](https://thomasweise.github.io) (汤卫思教授) of the 
School of Artificial Intelligence and Big Data ([人工智能与大数据学院](http://www.hfuu.edu.cn/aibd)) at
[Hefei University](http://www.hfuu.edu.cn/english) ([合肥大学](http://www.hfuu.edu.cn)) in
Hefei, Anhui, China (中国安徽省合肥市) via
email to [tweise@hfuu.edu.cn](mailto:tweise@hfuu.edu.cn) with CC to [tweise@ustc.edu.cn](mailto:tweise@ustc.edu.cn).
