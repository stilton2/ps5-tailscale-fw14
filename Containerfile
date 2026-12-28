# Imagen para compilar ps5-tailscale sin instalar nada en el portátil.
FROM registry.fedoraproject.org/fedora:44
RUN dnf -y install --setopt=install_weak_deps=False \
      clang lld llvm llvm-devel make git wget unzip xz python3 python3-pyelftools \
      file binutils diffutils findutils which patch && dnf clean all
ARG GO_VER=1.27.1
ARG GO_SHA=63d339f0da5ab53635a56f2490a7984dfe12dfcff22ad749f63edaf590168445
RUN wget -q -O /tmp/go.tgz https://go.dev/dl/go${GO_VER}.linux-amd64.tar.gz \
 && echo "${GO_SHA}  /tmp/go.tgz" | sha256sum -c - \
 && mkdir /opt/go-pristine && tar -C /opt/go-pristine --strip-components=1 -xzf /tmp/go.tgz && rm /tmp/go.tgz
WORKDIR /w
