# syntax=docker/dockerfile:1.4
FROM ghcr.io/thomasweise/workbuddy_plain:v2026.12.24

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
# Patch assets are build-time only and never become part of the runtime environment.
ARG WORKBUDDY_PATCHES_DIR="/tmp/resources/patches"

# HOME is intentionally declared after the root-only build step below, so that
# step keeps the default /root.
# CARGO_HOME is needed by that step and is therefore pinned here.
# start_session.sh sets HOME to the same path at runtime.
ENV CARGO_HOME=/home/user/.cargo
ENV RUSTUP_DIST_SERVER=https://rsproxy.cn
ENV RUSTUP_UPDATE_ROOT=https://rsproxy.cn/rustup

# LibreOffice: install the GUI family only.
# Do not add libreoffice-core-nogui; it breaks libreoffice-calc, libreoffice-impress and libreoffice-writer.
# A single bind mount of resources/ replaces the individual file mounts.
# Compatibility symlinks preserve the /tmp/<name> paths used by the build
# scripts without changing their contents.
# Bash is required so the RUN steps can source common.sh with strict mode.
SHELL ["/bin/bash", "-c"]
RUN --mount=type=bind,source=resources,target=/tmp/resources \
    for f in /tmp/resources/*; do ln -sfn "$f" "/tmp/$(basename "$f")"; done &&\
    . /usr/local/libexec/workbuddy-build/common.sh &&\
    log "Beginning with first build step under root." &&\
    log "Making frontend non-interactive." &&\
    export DEBIAN_FRONTEND=noninteractive &&\
    log "Updating the package cache." &&\
    apt-get update &&\
    log "Now installing LaTeX and the requirements of Lean4." &&\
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
    log "Creating fd compatibility symlink." &&\
    fd_bin="$(command -v fdfind || command -v fd || true)" &&\
    if [ -n "$fd_bin" ] && [ "$fd_bin" != /usr/local/bin/fd ]; then ln -sf "$fd_bin" /usr/local/bin/fd; fi &&\
    log "Cleaning apt caches." &&\
    apt-get -y clean &&\
    log "Deleting useless cached files." &&\
	rm -rf /var/cache/apt/archives/ /var/lib/apt/lists/* &&\
    log "Cleaning useless TeX Live files." &&\
    (rm -rf /usr/share/texmf/source || true) &&\
    (rm -rf /usr/share/texlive/texmf-dist/source || true) &&\
    find /usr/share/texlive -type f -name "readme*.*" -delete &&\
    find /usr/share/texlive -type f -name "README*.*" -delete &&\
    (rm -rf /usr/share/texlive/release-texlive.txt || true) &&\
    (rm -rf /usr/share/texlive/doc.html || true) &&\
    (rm -rf /usr/share/texlive/index.html || true) &&\
    log "Now updating fonts cache, because maybe new fonts came in with TeX Live." &&\
    fc-cache -fv &&\
    log "Printing TeX Life version." &&\
    tex --version &&\
    log "Installing neutral qpdf, Ghostscript and tar launchers." &&\
    /bin/bash /tmp/fix_sandbox_tools.sh &&\
    log "Installing the Autotools native-rm wrapper." &&\
    /bin/bash /tmp/fix_autotools_sandbox.sh &&\
    log "Printing Python version." &&\
    python3 --version &&\
    log "Setting up PRISM." &&\
    /bin/bash /tmp/install_prism.sh &&\
    log "Setting up cvc5." &&\
    /bin/bash /tmp/install_cvc5.sh &&\
    log "Fixing GIMP Python dependencies." &&\
    /bin/bash /tmp/fix_gimp.sh &&\
    log "Installing neutral cvc5 and GIMP launchers." &&\
    /bin/bash /tmp/fix_research_cli.sh &&\
    log "Setting up Storm." &&\
    /bin/bash /tmp/install_storm.sh &&\
    log "Applying the QEPCAD fix." &&\
    /bin/bash /tmp/fix_qepcad.sh &&\
    log "Installing the DuckDB CLI." &&\
    /bin/bash /tmp/install_duckdb_cli.sh &&\
    log "Installing Arb and MPFI compatibility headers." &&\
    /bin/bash /tmp/fix_math_libs.sh &&\
    log "Setting up Cargo." &&\
    mkdir -p "$CARGO_HOME" && chown user:user "$CARGO_HOME" &&\
    log "Cleaning up useless stuff." &&\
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
    log "Now purging temp files." &&\
    (find /tmp -mindepth 1 -maxdepth 1 -exec rm -rf {} + || true) &&\
    (rm -rf /tmp/* || true) &&\
    log "Finished first build step under 'root'."


# The root-only build step is complete; HOME can now be set before the COPY
# below, which needs it.
# The later root-only GIMP step does not read HOME.
ENV HOME=/home/user
# The base plain image provides patch.sh and common.sh at /usr/local/libexec/workbuddy-build.
# WORKBUDDY_PATCHES_DIR is a build ARG declared near the top, so BuildKit exports
# it into every RUN but it is not an image ENV.
# The base image's start_session.sh strips it with "env -u" before creating the
# dbus session, so the build-only value never reaches the session even while the
# ARG is visible to the RUN steps.

# configure Rust, cargo, etc. to use domestic mirrors
COPY --chown=user resources/cargo_config.toml ${HOME}/.cargo/config.toml


USER user

RUN --mount=type=bind,source=resources,target=/tmp/resources \
    for f in /tmp/resources/*; do ln -sfn "$f" "/tmp/$(basename "$f")"; done &&\
    . /usr/local/libexec/workbuddy-build/common.sh &&\
    ln -sfn /tmp/resources/python-requirements.txt /tmp/requirements.txt &&\
    ln -sfn /tmp/resources/python-requirements_force.txt /tmp/requirements_force.txt &&\
    ln -sfn /tmp/resources/python-mcp.txt /tmp/mcp.txt &&\
    ln -sfn /tmp/resources/skills /tmp/workbuddy-skills &&\
    log "Beginning second build step as 'user'." &&\
    log "Making frontend non-interactive." &&\
    export DEBIAN_FRONTEND=noninteractive &&\
    log "Setting up Maven." &&\
    /bin/bash /tmp/install_maven.sh &&\
    log "Now installing LEAN." &&\
    /bin/bash /tmp/install_lean.sh &&\
    log "Done with Lean." &&\
    log "Now installing Julia." &&\
    /bin/bash /tmp/install_julia.sh &&\
    log "Done with Julia." &&\
    cd "/tmp/" &&\
    log "Now installing all Python elements." &&\
    /bin/bash /tmp/install_python.sh &&\
    log "Installing selected WorkBuddy skills." &&\
    /bin/bash /tmp/workbuddy-skills/install_workbuddy_skills.sh /tmp/workbuddy-skills/manifest.tsv &&\
    log "Installing skill prerequisites and references." &&\
    /bin/bash /tmp/fix_skills_extras.sh &&\
    log "Ensuring that .workbuddy and the agent workspace exist." &&\
    mkdir -p "${HOME}/.workbuddy" "${HOME}/WorkBuddy" &&\
    log "Now purging temp files." &&\
    (find /tmp -mindepth 1 -maxdepth 1 -exec rm -rf {} + || true) &&\
    (rm -rf /tmp/* || true) &&\
    log "The second build step is now complete."


# Updating path
ENV PATH="${HOME}/.elan/bin:${HOME}/mathlib4:${HOME}/.juliaup/bin:${HOME}/.julia/bin:${HOME}/.local/bin:${PATH}"


# WorkBuddy preserves a pre-set BASH_ENV and only injects its own when unset.
# The base image's start_session.sh forwards the environment to the session,
# so setting BASH_ENV here makes the cs image's wb-autotools helper the default
# for all WorkBuddy shell commands without touching any base image start script.
ENV BASH_ENV="${HOME}/.local/libexec/wb-sandbox-tools/wb-autotools-bash-env.sh"


# Setting up the MCP files.
# The JSON is a template: expand the paths from the image environment so that
# changing VIRTUAL_ENV or HOME cannot leave stale hard-coded paths behind.
# PATH at this point already contains the venv and all tool directories added
# above.
# Keep a canonical copy outside .workbuddy: at runtime a config volume is
# mounted there and would hide this file from the post-build verifier.
RUN --mount=type=bind,source=resources,target=/tmp/resources \
    for f in /tmp/resources/*; do ln -sfn "$f" "/tmp/$(basename "$f")"; done &&\
    . /usr/local/libexec/workbuddy-build/common.sh &&\
    ln -sfn /tmp/resources/mcp.json /tmp/mcp.json.template &&\
    install -d -o user -g user -m 0755 "${HOME}/.workbuddy" &&\
    envsubst '${VIRTUAL_ENV} ${HOME} ${PATH} ${WORKBUDDY_WORKSPACE_ROOTS}' < /tmp/mcp.json.template > "${HOME}/.workbuddy/mcp.json" &&\
    chmod 0644 "${HOME}/.workbuddy/mcp.json" &&\
    "${VIRTUAL_ENV}/bin/python3" -c 'import json,sys; json.load(open(sys.argv[1], encoding="utf-8"))' "${HOME}/.workbuddy/mcp.json" &&\
    ! grep -q '[$][{]' "${HOME}/.workbuddy/mcp.json" &&\
    /bin/bash /tmp/verify_mcp_config.sh "${HOME}/.workbuddy/mcp.json" &&\
    cp "${HOME}/.workbuddy/mcp.json" "${HOME}/workbuddy_cs_mcp.json" &&\
    log "Now purging temp files." &&\
    (find /tmp -mindepth 1 -maxdepth 1 -exec rm -rf {} + || true) &&\
    (rm -rf /tmp/* || true) &&\
    log "MCP configuration written to ${HOME}/.workbuddy/mcp.json and ${HOME}/workbuddy_cs_mcp.json."

COPY --chown=user resources/mcp_fastmcp_compat_launcher.py "${HOME}/mcp_fastmcp_compat_launcher.py"
COPY --chown=user --chmod=0755 resources/run_jupymcp.sh "${HOME}/run_jupymcp.sh"


# Record installed tool versions and run lightweight functionality checks.
# Keep the final image user root: start_session.sh starts as root and su's to user.
USER user
RUN --mount=type=bind,source=resources,target=/tmp/resources \
    for f in /tmp/resources/*; do ln -sfn "$f" "/tmp/$(basename "$f")"; done &&\
    . /usr/local/libexec/workbuddy-build/common.sh &&\
    log "Recording tool versions." &&\
    /bin/bash /tmp/record_versions.sh &&\
    log "Now dumping all versions of all installed tools." &&\
    cat "${HOME}/workbuddy_cs_versions.md" &&\
    log "Running the build-time workbuddy_cs verification." &&\
    /bin/bash /tmp/verify_cs_build.sh &&\
    log "Now purging temp files." &&\
    (find /tmp -mindepth 1 -maxdepth 1 -exec rm -rf {} + || true) &&\
    (rm -rf /tmp/* || true) &&\
    log "Verification and version recording passed. All is done, we built the image workbuddy_cs."

# Switching back to root.
USER root

# Set the working directory to the shared workbuddy workspace.
WORKDIR /workspace
