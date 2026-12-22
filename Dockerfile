FROM fedora:45

# Install base dependencies
RUN set -eux; \
    timeout --preserve-status 120 dnf -y update && \
    timeout --preserve-status 120 dnf -y install \
        curl \
        wget \
        git \
        unzip \
        ca-certificates \
        make \
        gcc \
        gcc-c++ \
        openssl-devel \
        zlib-devel \
        libpq-devel \
        tar \
        which \
        jq \
        python3-pip \
        coreutils \
        xorg-x11-server-Xvfb \
        openssl-devel \
        openssl3-libs && \
    timeout --preserve-status 120 dnf clean all || { \
        echo "::error::Base dependencies installation failed or timed out"; \
        exit 1; \
    }

# Install Docker CLI (official script sets up the repo; CLI only, no engine)
RUN set -eux; \
    timeout --preserve-status 120 curl -fsSL \
        https://get.docker.com -o get-docker.sh && \
    timeout --preserve-status 120 sh get-docker.sh --setup-repo && \
    timeout --preserve-status 120 dnf -y install \
        docker-ce-cli docker-buildx-plugin && \
    timeout --preserve-status 120 dnf clean all && \
    rm get-docker.sh || { \
        echo "::error::Docker CLI installation failed or timed out"; \
        exit 1; \
    }

# Install Oracle Java (latest LTS, 25)
RUN set -eux; \
    timeout --preserve-status 120 curl -fsSL \
        https://download.oracle.com/java/25/latest/jdk-25_linux-x64_bin.tar.gz \
        -o /tmp/jdk.tar.gz && \
    mkdir -p /opt/oracle && \
    timeout --preserve-status 120 tar -xzf /tmp/jdk.tar.gz -C /opt/oracle && \
    rm /tmp/jdk.tar.gz && \
    JDK_DIR=$(ls -d /opt/oracle/jdk-* | head -n1) && \
    ln -s "$JDK_DIR" /opt/oracle/jdk || { \
        echo "::error::Java installation failed or timed out"; \
        exit 1; \
    }
ENV JAVA_HOME=/opt/oracle/jdk
ENV PATH="${JAVA_HOME}/bin:${PATH}"

RUN timeout --preserve-status 120 dnf install -y maven || { \
    echo "::error::Maven installation failed or timed out"; \
    exit 1; \
}

# Install Oracle PHP (latest stable)
# Add Remi's RPM repository and install PHP 8.6
RUN set -eux; \
    timeout --preserve-status 120 dnf -y install dnf-plugins-core && \
    timeout --preserve-status 120 dnf -y install \
        "https://rpms.remirepo.net/fedora/remi-release-$(rpm -E %fedora).rpm" && \
    timeout --preserve-status 120 dnf module reset php -y && \
    timeout --preserve-status 120 dnf module enable php:remi-8.6 -y && \
    timeout --preserve-status 120 dnf -y install php && \
    timeout --preserve-status 120 dnf clean all || { \
        echo "::error::PHP installation failed or timed out"; \
        exit 1; \
    }

# Install Composer
RUN set -eux; \
    timeout --preserve-status 120 bash -o pipefail -c \
        'curl -fsSL https://getcomposer.org/installer | \
            php -- --install-dir=/usr/local/bin --filename=composer' || { \
        echo "::error::Composer installation failed or timed out"; \
        exit 1; \
    }

# Install Go (latest stable)
ENV GO_VERSION=1.27.5
RUN set -eux; \
    timeout --preserve-status 120 wget \
        "https://go.dev/dl/go${GO_VERSION}.linux-amd64.tar.gz" && \
    timeout --preserve-status 120 tar -C /usr/local \
        -xzf "go${GO_VERSION}.linux-amd64.tar.gz" && \
    rm "go${GO_VERSION}.linux-amd64.tar.gz" || { \
        echo "::error::Go installation failed or timed out"; \
        exit 1; \
    }
ENV PATH="/usr/local/go/bin:${PATH}"

# Install kubectl
RUN set -eux; \
    KUBECTL_VERSION=$(timeout --preserve-status 120 curl -fsSL \
        https://dl.k8s.io/release/stable.txt) && \
    timeout --preserve-status 120 curl -fsSLO \
        "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl" && \
    chmod +x kubectl && \
    mv kubectl /usr/local/bin/kubectl || { \
        echo "::error::kubectl installation failed or timed out"; \
        exit 1; \
    }

RUN timeout --preserve-status 120 mkdir -p /workspaces
# Set working directory
WORKDIR /workspaces

# Create user chris with UID 1000 and GID 1000 (adjust as needed)

# Create docker group matching the host's docker GID (check with: getent group docker),
# then add chris to docker group so the mounted host socket is usable
ARG DOCKER_GID=963
RUN { timeout --preserve-status 120 groupdel -f docker || true; } && \
    timeout --preserve-status 120 groupadd -g ${DOCKER_GID} docker && \
    timeout --preserve-status 120 useradd -m -u 1000 -s /bin/bash chris && \
    timeout --preserve-status 120 usermod -aG docker chris && \
    timeout --preserve-status 120 chown chris:chris /workspaces || { \
        echo "::error::User setup failed or timed out"; \
        exit 1; \
    }

USER chris

# Install Rust (via rustup)
RUN set -eux; \
    timeout --preserve-status 120 bash -o pipefail -c \
        'curl https://sh.rustup.rs -sSf | sh -s -- -y' && \
    . "$HOME/.cargo/env" && \
    timeout --preserve-status 120 rustup component add rust-src || { \
        echo "::error::Rust installation failed or timed out"; \
        exit 1; \
    }
ENV PATH="/home/chris/.cargo/bin:${PATH}"

ENV NVM_DIR="/home/chris/.nvm"
ENV NVM_SYMLINK_CURRENT=true
RUN set -eux; \
    NVM_VERSION=$(timeout --preserve-status 120 bash -o pipefail -c \
        'curl -fsSL https://api.github.com/repos/nvm-sh/nvm/releases/latest | \
            jq -r ".tag_name"') && \
    export NVM_VERSION && \
    timeout --preserve-status 120 bash -o pipefail -c \
        'curl -fsSL \
            "https://raw.githubusercontent.com/nvm-sh/nvm/${NVM_VERSION}/install.sh" | \
            bash' && \
    timeout --preserve-status 120 bash -c \
        '. "$NVM_DIR/nvm.sh" && nvm install --lts && nvm use --lts' && \
    timeout --preserve-status 120 bash -c \
        '. "$NVM_DIR/nvm.sh" && nvm use --lts && npm install -g typescript' && \
    timeout --preserve-status 120 bash -c \
        '. "$NVM_DIR/nvm.sh" && nvm use --lts && npm install -g bun' && \
    timeout --preserve-status 120 bash -c \
        '. "$NVM_DIR/nvm.sh" && nvm use --lts && \
            npm install -g @anthropic-ai/claude-code' && \
    timeout --preserve-status 120 bash -c \
        '. "$NVM_DIR/nvm.sh" && nvm use --lts && npm install -g opencode-ai' && \
    timeout --preserve-status 120 bash -c \
        '. "$NVM_DIR/nvm.sh" && nvm cache clear' || { \
        echo "::error::Node/NVM installation failed or timed out"; \
        exit 1; \
    }
ENV PATH="${NVM_DIR}/current/bin:${PATH}"

# Install agent skills (Ponytail and Taste Skill) globally for all agents
RUN set -eux; \
    timeout --preserve-status 120 npx -y skills add \
        DietrichGebert/ponytail -g --all --yes --no-telemetry && \
    timeout --preserve-status 120 npx -y skills add \
        Leonxlnx/taste-skill -g --all --yes --no-telemetry && \
    npm cache clean --force || { \
        echo "::error::Agent skills installation failed or timed out"; \
        exit 1; \
    }

# Install .NET SDKs: LTS + STS
RUN timeout --preserve-status 120 curl -sSL \
        https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh && \
    chmod +x /tmp/dotnet-install.sh || { \
        echo "::error::Dotnet installer setup failed or timed out"; \
        exit 1; \
    }

# Install latest .NET LTS SDK
RUN timeout --preserve-status 120 /tmp/dotnet-install.sh \
        --channel LTS --install-dir /home/chris/.dotnet || { \
        echo "::error::.NET LTS SDK installation failed or timed out"; \
        exit 1; \
    }

# Install latest .NET STS SDK
RUN timeout --preserve-status 120 /tmp/dotnet-install.sh \
        --channel STS --install-dir /home/chris/.dotnet || { \
        echo "::error::.NET STS SDK installation failed or timed out"; \
        exit 1; \
    }

# Clean up
RUN rm /tmp/dotnet-install.sh

ENV DOTNET_ROOT="/home/chris/.dotnet"
ENV PATH="/home/chris/.dotnet:${PATH}"

# Print versions for verification
RUN timeout --preserve-status 120 dotnet --list-sdks && \
    timeout --preserve-status 120 bash -c \
        '. "$NVM_DIR/nvm.sh" && node --version && npm --version && tsc --version' && \
    timeout --preserve-status 120 php --version && \
    timeout --preserve-status 120 composer --version && \
    timeout --preserve-status 120 go version && \
    timeout --preserve-status 120 java -version || { \
        echo "::error::Version verification failed or timed out"; \
        exit 1; \
    }

# Install powershell
RUN timeout --preserve-status 120 dotnet tool install --global PowerShell || { \
    echo "::error::PowerShell installation failed or timed out"; \
    exit 1; \
}

# Install GitHub CLI (latest binary release)
RUN set -eux; \
    GH_VERSION=$(timeout --preserve-status 120 bash -o pipefail -c \
        'curl -fsSL https://api.github.com/repos/cli/cli/releases/latest | \
            jq -r ".tag_name" | sed "s/v//"') && \
    timeout --preserve-status 120 curl -fsSL \
        "https://github.com/cli/cli/releases/download/v${GH_VERSION}/gh_${GH_VERSION}_linux_amd64.tar.gz" \
        -o /tmp/gh.tar.gz && \
    timeout --preserve-status 120 tar -xf /tmp/gh.tar.gz -C /tmp && \
    mkdir -p /home/chris/.local/bin && \
    mv "/tmp/gh_${GH_VERSION}_linux_amd64/bin/gh" /home/chris/.local/bin/ && \
    rm -rf /tmp/gh.tar.gz "/tmp/gh_${GH_VERSION}_linux_amd64" || { \
        echo "::error::GitHub CLI installation failed or timed out"; \
        exit 1; \
    }

# Install AWS CLI v2 (user space)
RUN set -eux; \
    timeout --preserve-status 120 curl -fsSL \
        "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" \
        -o /tmp/awscliv2.zip && \
    timeout --preserve-status 120 unzip /tmp/awscliv2.zip -d /tmp && \
    timeout --preserve-status 120 /tmp/aws/install \
        --install-dir /home/chris/.local/aws-cli \
        --bin-dir /home/chris/.local/bin && \
    rm -rf /tmp/awscliv2.zip /tmp/aws || { \
        echo "::error::AWS CLI installation failed or timed out"; \
        exit 1; \
    }

# Install Azure CLI (user space via pip)
RUN timeout --preserve-status 120 pip3 install --user azure-cli || { \
    echo "::error::Azure CLI installation failed or timed out"; \
    exit 1; \
}

# Install Google Cloud CLI (user space)
RUN set -eux; \
    timeout --preserve-status 120 curl -fsSL \
        https://dl.google.com/dl/cloudsdk/channels/rapid/downloads/google-cloud-cli-linux-x86_64.tar.gz \
        -o /tmp/google-cloud-cli.tar.gz && \
    timeout --preserve-status 120 tar -xf /tmp/google-cloud-cli.tar.gz -C /home/chris && \
    timeout --preserve-status 120 /home/chris/google-cloud-sdk/install.sh \
        --quiet --path-update=false --command-completion=false && \
    rm /tmp/google-cloud-cli.tar.gz || { \
        echo "::error::Google Cloud CLI installation failed or timed out"; \
        exit 1; \
    }

ENV PATH="/home/chris/.local/bin:/home/chris/google-cloud-sdk/bin:${PATH}"

CMD ["bash"]
