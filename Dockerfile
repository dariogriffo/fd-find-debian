FROM debian:bookworm

ARG fd_find_VERSION
ARG BUILD_VERSION
ARG FULL_VERSION
ARG ARCH
ARG FD_RELEASE
ARG FD_DEPENDS

RUN mkdir -p /output/DEBIAN /output/usr/bin /output/usr/share/doc/fd-find

# Same layout as Debian's and Ubuntu's own fd-find: /usr/bin/fd belongs to
# fdclone, so the binary lives in /usr/lib/cargo/bin/fd and the command is
# /usr/bin/fdfind, a symlink to it.
COPY ${FD_RELEASE}/fd /output/usr/lib/cargo/bin/fd
RUN ln -s ../lib/cargo/bin/fd /output/usr/bin/fdfind

# Man page renamed to fdfind, as in the archives
COPY ${FD_RELEASE}/fd.1 /output/usr/share/man/man1/fdfind.1
RUN gzip -9n /output/usr/share/man/man1/fdfind.1

# Completions at the archive package's paths (fd.bash, _fd, fd.fish), plus
# upstream's fdfind shims so fdfind<TAB> completes too. Upstream's bash shim
# sources completions/fd; the archive layout names that file fd.bash.
COPY ${FD_RELEASE}/autocomplete/fd.bash /output/usr/share/bash-completion/completions/fd.bash
COPY ${FD_RELEASE}/autocomplete/fdfind.bash /output/usr/share/bash-completion/completions/fdfind.bash
RUN sed -i 's#^source /usr/share/bash-completion/completions/fd$#source /usr/share/bash-completion/completions/fd.bash#' /output/usr/share/bash-completion/completions/fdfind.bash \
    && grep -q '^source /usr/share/bash-completion/completions/fd.bash$' /output/usr/share/bash-completion/completions/fdfind.bash
COPY ${FD_RELEASE}/autocomplete/_fd /output/usr/share/zsh/vendor-completions/_fd
COPY ${FD_RELEASE}/autocomplete/_fdfind /output/usr/share/zsh/vendor-completions/_fdfind
COPY ${FD_RELEASE}/autocomplete/fd.fish /output/usr/share/fish/vendor_completions.d/fd.fish
COPY ${FD_RELEASE}/autocomplete/fdfind.fish /output/usr/share/fish/vendor_completions.d/fdfind.fish

COPY output/DEBIAN/control /output/DEBIAN/
COPY output/DEBIAN/postinst /output/DEBIAN/postinst
COPY output/copyright /output/usr/share/doc/fd-find/
COPY output/changelog.Debian /output/usr/share/doc/fd-find/
COPY debian/README.Debian /output/usr/share/doc/fd-find/
COPY ${FD_RELEASE}/CHANGELOG.md /output/usr/share/doc/fd-find/changelog

RUN sed -i "s/FULL_VERSION/$FULL_VERSION/" /output/usr/share/doc/fd-find/changelog.Debian
RUN gzip -9n /output/usr/share/doc/fd-find/changelog.Debian /output/usr/share/doc/fd-find/changelog
RUN sed -i "s/fd_find_VERSION/$fd_find_VERSION/" /output/DEBIAN/control
RUN sed -i "s/BUILD_VERSION/$BUILD_VERSION/" /output/DEBIAN/control
RUN sed -i "s/SUPPORTED_ARCHITECTURES/$ARCH/" /output/DEBIAN/control
RUN sed -i "s/FD_DEPENDS/$FD_DEPENDS/" /output/DEBIAN/control

# Normalise modes: COPY keeps the build host's (a 002 umask makes files group-writable)
RUN chmod -R u=rwX,go=rX /output && chmod 755 /output/usr/lib/cargo/bin/fd /output/DEBIAN/postinst

RUN dpkg-deb -Zxz --build /output /fd-find_${FULL_VERSION}.deb
