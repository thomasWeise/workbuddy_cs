# syntax=docker/dockerfile:1.4
FROM ghcr.io/thomasweise/workbuddy_plain:v2026.12.22

# Restore the working directory to root.
WORKDIR /

USER root

# Build-time pins; override with --build-arg if needed.
ARG GITHUB_PROXY="https://ghproxy.net/"
ARG PRISM_VERSION="v4.12"
ARG LEAN_VERSION="v4.37.1"
ARG ELAN_VERSION="v4.5.0"
ARG JULIA_VERSION="1.13.5"
ARG JULIA_MCP_COMMIT="06e83b1569a736f16a3c58f4b39e44fc33ad28bb"
ARG CVC5_VERSION="cvc5-1.5.0"

# HOME is intentionally declared after the root-only build step below, so that
# step keeps the default /root.
# CARGO_HOME is needed by that step and is therefore pinned here.
# start_session.sh sets HOME to the same path at runtime.
ENV CARGO_HOME=/home/user/.cargo
ENV RUSTUP_DIST_SERVER=https://rsproxy.cn
ENV RUSTUP_UPDATE_ROOT=https://rsproxy.cn/rustup

# LibreOffice: install the GUI family only.
# Do not add libreoffice-core-nogui; it breaks libreoffice-calc, libreoffice-impress and libreoffice-writer.
RUN --mount=type=bind,source=resources/fix_gimp.sh,target=/tmp/fix_gimp.sh \
    --mount=type=bind,source=resources/fix_math_libs.sh,target=/tmp/fix_math_libs.sh \
    --mount=type=bind,source=resources/fix_qepcad.sh,target=/tmp/fix_qepcad.sh \
    --mount=type=bind,source=resources/fix_research_cli.sh,target=/tmp/fix_research_cli.sh \
    --mount=type=bind,source=resources/fix_sandbox_tools.sh,target=/tmp/fix_sandbox_tools.sh \
    --mount=type=bind,source=resources/fix_autotools_sandbox.sh,target=/tmp/fix_autotools_sandbox.sh \
    --mount=type=bind,source=resources/install_cvc5.sh,target=/tmp/install_cvc5.sh \
    --mount=type=bind,source=resources/install_duckdb_cli.sh,target=/tmp/install_duckdb_cli.sh \
    --mount=type=bind,source=resources/install_prism.sh,target=/tmp/install_prism.sh \
    --mount=type=bind,source=resources/install_storm.sh,target=/tmp/install_storm.sh \
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Beginning with first build step under root." &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Making frontend non-interactive." &&\
    export DEBIAN_FRONTEND=noninteractive &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Updating the package cache." &&\
    apt-get update &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing LaTeX and the requirements of Lean4." &&\
	apt-get install -y --fix-missing --no-install-recommends \
        aspell \
        aspell-en \
        autoconf \
        automake \
        biber \
        build-essential \
        cargo \
        clang \
        clangd \
        clang-format \
        clang-tidy \
        cmake \
        cppcheck \
        cpplint \
        curl \
        default-jdk-headless \
        default-jre-headless \
        fd-find \
        fig2dev \
        fonts-tuffy \
        gcc \
        gettext-base \
        gimp \
        git \
        glpk-utils \
        gnuplot \
        highs \
        hyperfine \
        imagemagick \
        inkscape \
        jbig2 \
        just \
        latex-cjk-all \
        latex-cjk-chinese-arphic-bkai00mp \
        latex-cjk-chinese-arphic-bsmi00lp \
        latex-cjk-chinese-arphic-gbsn00lp \
        latex-cjk-chinese-arphic-gkai00mp \
        latex-cjk-common \
        latex-cjk-chinese \
        less \
        libarchive-dev \
        libboost-dev \
        libcln-dev \
        libflint-dev \
        libginac-dev \
        libglpk-dev \
        libgmp-dev \
        libhighs-dev \
        libimage-magick-perl \
        libltdl-dev \
        libmpc-dev \
        libmpfi-dev \
        libmpfr-dev \
        libopencv-dev \
        libopencv-java \
        libreoffice-calc \
        libreoffice-common \
        libreoffice-impress \
        libreoffice-writer \
        libssl-dev \
        libtool \
        libtool-bin \
        libuv1-dev \
        libwmf-bin \
        libxcb-dri3-0 \
        libxerces-c-dev \
        libz3-dev \
        linux-headers-generic \
        linux-tools-common \
        linux-tools-generic \
        maven \
        musl-dev \
        octave \
        ocrmypdf \
        opencv-data \
        openssh-client \
        pandoc \
        parallel \
        patch \
        pkg-config \
        pngquant \
        python3-dev \
        qepcad \
        rust-all \
        shfmt \
        shellcheck \
        texlive-full \
        texlive-lang-chinese \
        texlive-lang-cjk \
        texlive-pictures \
        time \
        tk \
        uncrustify \
        unpaper \
        valgrind \
        wget \
        z3 &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Creating fd compatibility symlink." &&\
    fd_bin="$(command -v fdfind || command -v fd || true)" &&\
    if [ -n "$fd_bin" ] && [ "$fd_bin" != /usr/local/bin/fd ]; then ln -sf "$fd_bin" /usr/local/bin/fd; fi &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Cleaning apt caches." &&\
    apt-get -y clean &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Deleting useless cached files." &&\
	rm -rf /var/cache/apt/archives/ /var/lib/apt/lists/* &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Cleaning useless TeX Live files." &&\
    (rm -rf /usr/share/texmf/source || true) &&\
    (rm -rf /usr/share/texlive/texmf-dist/source || true) &&\
    find /usr/share/texlive -type f -name "readme*.*" -delete &&\
    find /usr/share/texlive -type f -name "README*.*" -delete &&\
    (rm -rf /usr/share/texlive/release-texlive.txt || true) &&\
    (rm -rf /usr/share/texlive/doc.html || true) &&\
    (rm -rf /usr/share/texlive/index.html || true) &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now updating fonts cache, because maybe new fonts came in with TeX Live." &&\
    fc-cache -fv &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Printing TeX Life version." &&\
    tex --version &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing neutral qpdf, Ghostscript and tar launchers." &&\
    /bin/bash /tmp/fix_sandbox_tools.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing the Autotools native-rm wrapper." &&\
    /bin/bash /tmp/fix_autotools_sandbox.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Printing Python version." &&\
    python3 --version &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Setting up PRISM." &&\
    /bin/bash /tmp/install_prism.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Setting up cvc5." &&\
    /bin/bash /tmp/install_cvc5.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Fixing GIMP Python dependencies." &&\
    /bin/bash /tmp/fix_gimp.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing neutral cvc5 and GIMP launchers." &&\
    /bin/bash /tmp/fix_research_cli.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Setting up Storm." &&\
    /bin/bash /tmp/install_storm.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Applying the QEPCAD fix." &&\
    /bin/bash /tmp/fix_qepcad.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing the DuckDB CLI." &&\
    /bin/bash /tmp/install_duckdb_cli.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing Arb and MPFI compatibility headers." &&\
    /bin/bash /tmp/fix_math_libs.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Setting up Cargo." &&\
    mkdir -p "$CARGO_HOME" && chown user:user "$CARGO_HOME" &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Cleaning up useless stuff." &&\
    rm -rf /usr/share/groff/* /usr/share/info/* &&\
    rm -rf /usr/share/lintian/* /usr/share/linda/* /var/cache/man/* &&\
    rm -rf /usr/share/man &&\
    mkdir -p /usr/share/man &&\
    find /usr/share/doc -depth -type f ! -name copyright -delete &&\
    find /usr/share/doc -type f -name "*.pdf" -delete &&\
    find /usr/share/doc -type f -name "*.gz" -delete &&\
    find /usr/share/doc -type f -name "*.tex" -delete &&\
    (find /usr/share/doc -type d -empty -delete || true) &&\
    mkdir -p /usr/share/doc &&\
    mkdir -p /usr/share/info &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now purging temp files." &&\
    (find /tmp -mindepth 1 -maxdepth 1 -exec rm -rf {} + || true) &&\
    (rm -rf /tmp/* || true) &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Finished first build step under 'root'."


# The root-only build step is complete; HOME can now be set before the COPY
# below, which needs it.
# The later root-only GIMP step does not read HOME.
ENV HOME=/home/user

# configure Rust, cargo, etc. to use domestic mirrors
COPY --chown=user resources/cargo_config.toml ${HOME}/.cargo/config.toml


USER user

RUN --mount=type=bind,source=resources/cv5_dnn_compat.py,target=/tmp/cv5_dnn_compat.py \
    --mount=type=bind,source=resources/fix_clangd_mcp.sh,target=/tmp/fix_clangd_mcp.sh \
    --mount=type=bind,source=resources/fix_hydra.sh,target=/tmp/fix_hydra.sh \
    --mount=type=bind,source=resources/fix_lean_mcp.sh,target=/tmp/fix_lean_mcp.sh \
    --mount=type=bind,source=resources/fix_opencv_mcp.sh,target=/tmp/fix_opencv_mcp.sh \
    --mount=type=bind,source=resources/fix_papers_skills.sh,target=/tmp/fix_papers_skills.sh \
    --mount=type=bind,source=resources/papers_skills,target=/tmp/papers_skills \
    --mount=type=bind,source=resources/fix_papers_mcp.sh,target=/tmp/fix_papers_mcp.sh \
    --mount=type=bind,source=resources/fix_pulp_cylp.sh,target=/tmp/fix_pulp_cylp.sh \
    --mount=type=bind,source=resources/fix_sense2vec.sh,target=/tmp/fix_sense2vec.sh \
    --mount=type=bind,source=resources/fix_maven_decoder.sh,target=/tmp/fix_maven_decoder.sh \
    --mount=type=bind,source=resources/fix_sheetagent_mcp.sh,target=/tmp/fix_sheetagent_mcp.sh \
    --mount=type=bind,source=resources/fix_jupyter_mcp.sh,target=/tmp/fix_jupyter_mcp.sh \
    --mount=type=bind,source=resources/fix_julia_mcp.sh,target=/tmp/fix_julia_mcp.sh \
    --mount=type=bind,source=resources/fix_sagemath_mcp.sh,target=/tmp/fix_sagemath_mcp.sh \
    --mount=type=bind,source=resources/fix_z3smt_mcp.sh,target=/tmp/fix_z3smt_mcp.sh \
    --mount=type=bind,source=resources/install_julia.sh,target=/tmp/install_julia.sh \
    --mount=type=bind,source=resources/install_latex_mcp.sh,target=/tmp/install_latex_mcp.sh \
    --mount=type=bind,source=resources/install_lean.sh,target=/tmp/install_lean.sh \
    --mount=type=bind,source=resources/install_maven.sh,target=/tmp/install_maven.sh \
    --mount=type=bind,source=resources/install_nlp.sh,target=/tmp/install_nlp.sh \
    --mount=type=bind,source=resources/install_python.sh,target=/tmp/install_python.sh \
    --mount=type=bind,source=resources/install_python_mcps.sh,target=/tmp/install_python_mcps.sh \
    --mount=type=bind,source=resources/install_scholar_mcp.sh,target=/tmp/install_scholar_mcp.sh \
    --mount=type=bind,source=resources/install_sympy_mcp.sh,target=/tmp/install_sympy_mcp.sh \
    --mount=type=bind,source=resources/fix_sympy_mcp_catalog.py,target=/tmp/fix_sympy_mcp_catalog.py \
    --mount=type=bind,source=resources/maven_settings.xml,target=/tmp/maven_settings.xml \
    --mount=type=bind,source=resources/mpfi_compat.py,target=/tmp/mpfi_compat.py \
    --mount=type=bind,source=resources/passagemath_compat.py,target=/tmp/passagemath_compat.py \
    --mount=type=bind,source=resources/passagemath_cli.py,target=/tmp/passagemath_cli.py \
    --mount=type=bind,source=resources/python-requirements.txt,target=/tmp/requirements.txt \
    --mount=type=bind,source=resources/python-requirements_force.txt,target=/tmp/requirements_force.txt \
    --mount=type=bind,source=resources/python-mcp.txt,target=/tmp/mcp.txt \
    --mount=type=bind,source=resources/skills,target=/tmp/workbuddy-skills \
    --mount=type=bind,source=resources/fix_skills_extras.sh,target=/tmp/fix_skills_extras.sh \
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Beginning second build step as 'user'." &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Making frontend non-interactive." &&\
    export DEBIAN_FRONTEND=noninteractive &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Setting up Maven." &&\
    /bin/bash /tmp/install_maven.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing LEAN." &&\
    /bin/bash /tmp/install_lean.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done with Lean." &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing Julia." &&\
    /bin/bash /tmp/install_julia.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Done with Julia." &&\
    cd "/tmp/" &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now installing all Python elements." &&\
    /bin/bash /tmp/install_python.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing selected WorkBuddy skills." &&\
    /bin/bash /tmp/workbuddy-skills/install_workbuddy_skills.sh /tmp/workbuddy-skills/manifest.tsv &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Installing skill prerequisites and references." &&\
    /bin/bash /tmp/fix_skills_extras.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Ensuring that .workbuddy exists." &&\
    mkdir -p "${HOME}/.workbuddy" &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now purging temp files." &&\
    (find /tmp -mindepth 1 -maxdepth 1 -exec rm -rf {} + || true) &&\
    (rm -rf /tmp/* || true) &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): The second build step is now complete."


# Updating path
ENV PATH="${HOME}/.elan/bin:${HOME}/mathlib4:${HOME}/.juliaup/bin:${HOME}/.julia/bin:${HOME}/.local/bin:${PATH}"


# Setting up the MCP files.
# The JSON is a template: expand the paths from the image environment so that
# changing VIRTUAL_ENV or HOME cannot leave stale hard-coded paths behind.
# PATH at this point already contains the venv and all tool directories added
# above.
# Keep a canonical copy outside .workbuddy: at runtime a config volume is
# mounted there and would hide this file from the post-build verifier.
RUN --mount=type=bind,source=resources/mcp.json,target=/tmp/mcp.json.template \
    --mount=type=bind,source=resources/verify_mcp_config.sh,target=/tmp/verify_mcp_config.sh \
    install -d -o user -g user -m 0755 "${HOME}/.workbuddy" &&\
    envsubst '${VIRTUAL_ENV} ${HOME} ${PATH}' < /tmp/mcp.json.template > "${HOME}/.workbuddy/mcp.json" &&\
    chmod 0644 "${HOME}/.workbuddy/mcp.json" &&\
    "${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; json.load(open(sys.argv[1], encoding="utf-8"))' "${HOME}/.workbuddy/mcp.json" &&\
    ! grep -q '[$][{]' "${HOME}/.workbuddy/mcp.json" &&\
    /bin/bash /tmp/verify_mcp_config.sh "${HOME}/.workbuddy/mcp.json" &&\
    cp "${HOME}/.workbuddy/mcp.json" "${HOME}/workbuddy_cs_mcp.json" &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): MCP configuration written to ${HOME}/.workbuddy/mcp.json and ${HOME}/workbuddy_cs_mcp.json."

COPY --chown=user resources/mcp_fastmcp_compat_launcher.py "${HOME}/mcp_fastmcp_compat_launcher.py"
COPY --chown=user --chmod=0755 resources/run_jupymcp.sh "${HOME}/run_jupymcp.sh"


# Record installed tool versions and run lightweight functionality checks.
# Keep the final image user root: start_session.sh starts as root and su's to user.
USER user
RUN --mount=type=bind,source=resources/record_versions.sh,target=/tmp/record_versions.sh \
    --mount=type=bind,source=resources/verify_cs_build.sh,target=/tmp/verify_cs_build.sh \
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Recording tool versions." &&\
    /bin/bash /tmp/record_versions.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now dumping all versions of all installed tools." &&\
    cat "${HOME}/workbuddy_cs_versions.md" &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Running the build-time workbuddy_cs verification." &&\
    /bin/bash /tmp/verify_cs_build.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Verification and version recording passed. All is done, we built the image workbuddy_cs."

# Switching back to root.
USER root

# Set the working directory to the shared workbuddy workspace.
WORKDIR /workspace
