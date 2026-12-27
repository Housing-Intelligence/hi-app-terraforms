#!/usr/bin/env bash

set -euo pipefail

curl -fsSL https://awscli.amazonaws.com/v2/install.sh |
    sudo bash -s -- --system

aws --version
