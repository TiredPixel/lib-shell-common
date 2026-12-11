# Tracked in issue 12
# TRACK FROM docker.io/library/debian:13
# TRACK FROM docker.io/library/node:24
# TRACK ARG BSD_SHA256 sha256:https://dl.test/v${TOOL_VERSION}/bsd.tgz https://dl.test/v${TOOL_VERSION}/SUMS
# TRACK ARG RAW_SHA256 sha256:https://dl.test/${HELD}/raw.gz
# TRACK ARG TOOL_SHA256 sha256:https://dl.test/v${TOOL_VERSION}/tool.tgz https://dl.test/v${TOOL_VERSION}/SUMS
# TRACK ARG TOOL_VERSION github:o/tool
# TRACK LOCK js from=docker.io/library/node:24 npm:prettier@^3
# TRACK LOCK md from=docker.io/library/debian:13 pypi:mdformat~=1.0
from docker.io/library/debian:13 AS wheels
FROM --platform=$BUILDPLATFORM docker.io/library/debian@sha256:old AS dev
ARG HELD=1.0
ARG BSD_SHA256=old
ARG RAW_SHA256=old
ARG TOOL_SHA256=old
ARG TOOL_VERSION=0.9
FROM docker.io/library/node:24
