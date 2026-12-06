# syntax=docker/dockerfile:1.4
FROM ghcr.io/thomasweise/workbuddy_plain:v2026.12.06b

USER root

# Build-time pins; override with --build-arg if needed.
ARG GITHUB_PROXY="https://ghproxy.net/"
ARG PRISM_VERSION="v4.12"
ARG GLEAN_VERSION="v0.1.19"
ARG LEAN_VERSION="v4.37.0-rc2"
ARG ELAN_VERSION="v4.5.0"
ARG JULIA_VERSION="1.13.4"
ARG JULIA_MCP_COMMIT="06e83b1569a736f16a3c58f4b39e44fc33ad28bb"
ARG CVC5_VERSION="cvc5-1.4.2"

ENV CARGO_HOME=/home/user/.cargo
ENV RUSTUP_DIST_SERVER=https://rsproxy.cn
ENV RUSTUP_UPDATE_ROOT=https://rsproxy.cn/rustup

RUN --mount=type=bind,source=resources/install_cvc5.sh,target=/tmp/install_cvc5.sh \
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
        fig2dev \
        fonts-tuffy \
        gcc \
        gettext-base \
        ghostscript \
        gimp \
        git \
        glpk-utils \
        gnuplot \
        highs \
        imagemagick \
        inkscape \
        jbig2 \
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
        libreoffice-core-nogui \
        libssl-dev \
        libtool \
        libuv1-dev \
        libwmf-bin \
        libxcb-dri3-0 \
        libxerces-c-dev \
        libz3-dev \
        linux-headers-generic \
        maven \
        musl-dev \
        ocrmypdf \
        opencv-data \
        openssh-client \
        patch \
        pkg-config \
        pngquant \
        python3 \
        python3-cssselect \
        python3-dev \
        python3-numpy \
        python3-pip \
        python3-platformdirs \
        python3-scour \
        python3-venv \
        qepcad \
        qpdf \
        rust-all \
        tesseract-ocr \
        tesseract-ocr-chi-sim \
        tesseract-ocr-deu \
        tesseract-ocr-eng \
        texlive-full \
        texlive-lang-chinese \
        texlive-lang-cjk \
        texlive-pictures \
        tk \
        uncrustify \
        unpaper \
        wget \
        z3 &&\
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
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Printing Python version." &&\
    python3 --version &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Setting up PRISM." &&\
    /bin/bash /tmp/install_prism.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Setting up cvc5." &&\
    /bin/bash /tmp/install_cvc5.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Setting up Storm." &&\
    /bin/bash /tmp/install_storm.sh &&\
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


# configure Rust, cargo, etc. to use domestic mirrors
COPY --chown=user resources/cargo_config.toml /home/user/.cargo/config.toml


USER user

RUN --mount=type=bind,source=resources/fix_clangd_mcp.sh,target=/tmp/fix_clangd_mcp.sh \
    --mount=type=bind,source=resources/fix_lean_mcp.sh,target=/tmp/fix_lean_mcp.sh \
    --mount=type=bind,source=resources/install_julia.sh,target=/tmp/install_julia.sh \
    --mount=type=bind,source=resources/install_lean.sh,target=/tmp/install_lean.sh \
    --mount=type=bind,source=resources/install_maven.sh,target=/tmp/install_maven.sh \
    --mount=type=bind,source=resources/install_nlp.sh,target=/tmp/install_nlp.sh \
    --mount=type=bind,source=resources/install_python.sh,target=/tmp/install_python.sh \
    --mount=type=bind,source=resources/install_python_mcps.sh,target=/tmp/install_python_mcps.sh \
    --mount=type=bind,source=resources/maven_settings.xml,target=/tmp/maven_settings.xml \
    --mount=type=bind,source=resources/python-requirements.txt,target=/tmp/requirements.txt \
    --mount=type=bind,source=resources/python-requirements_force.txt,target=/tmp/requirements_force.txt \
    --mount=type=bind,source=resources/python-mcp.txt,target=/tmp/mcp.txt \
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
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Ensuring that .workbuddy exists." &&\
    mkdir -p "/home/user/.workbuddy" &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Now purging temp files." &&\
    (find /tmp -mindepth 1 -maxdepth 1 -exec rm -rf {} + || true) &&\
    (rm -rf /tmp/* || true) &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): The second build step is now complete."


# Updating path
ENV PATH="/home/user/.elan/bin:/home/user/mathlib4:/home/user/.juliaup/bin:/home/user/.julia/bin:/home/user/.local/bin:/home/user/venv/bin:${PATH}"
# Permanently activating virtual environment with all installed python packages
ENV VIRTUAL_ENV="/home/user/venv"


# Setting up the MCP files.
COPY --chown=user resources/mcp.json "/home/user/.workbuddy/mcp.json"
COPY --chown=user resources/mcp_fastmcp_compat_launcher.py "/home/user/mcp_fastmcp_compat_launcher.py"

# switching user to root and fixing GIMP's python dependencies.
USER root
RUN --mount=type=bind,source=resources/fix_gimp.sh,target=/tmp/fix_gimp.sh \
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Running GIMP fix." &&\
    /bin/bash /tmp/fix_gimp.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): All installation and setup is done, now we just need to record the tool versions."


# Record installed tool versions and run lightweight functionality checks.
# Keep the final image user root: start_session.sh starts as root and su's to user.
USER user
RUN --mount=type=bind,source=resources/record_versions.sh,target=/tmp/record_versions.sh \
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Recording tool versions." &&\
    /bin/bash /tmp/record_versions.sh &&\
    echo "$(date +'%0Y-%0m-%0d %0R:%0S'): Tool versions recorded. All is done, we built the image workbuddy_cs."

# Switching back to root.
USER root
