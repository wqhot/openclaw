#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"

IMAGE_NAME="${OPENCLAW_IMAGE:-openclaw}"
IMAGE_TAG="${OPENCLAW_TAG:-latest}"
TARGET_ARCH="${OPENCLAW_TARGET_ARCH:-arm64}"
OUTPUT_DIR="${OPENCLAW_OUTPUT_DIR:-$ROOT_DIR/dist}"
BUILDER_NAME="${OPENCLAW_BUILDER_NAME:-openclaw-cross-builder}"

FULL_IMAGE_NAME="${IMAGE_NAME}:${IMAGE_TAG}-${TARGET_ARCH}"
TAR_FILENAME="${IMAGE_NAME}-${IMAGE_TAG}-${TARGET_ARCH}.tar"
TAR_PATH="${OUTPUT_DIR}/${TAR_FILENAME}"

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

构建跨平台Docker镜像并导出为tar格式

环境变量:
  OPENCLAW_IMAGE          镜像名称 (默认: openclaw)
  OPENCLAW_TAG            镜像标签 (默认: latest)
  OPENCLAW_TARGET_ARCH    目标架构 (默认: arm64, 可选: amd64, arm64)
  OPENCLAW_OUTPUT_DIR     输出目录 (默认: <project-root>/dist)
  OPENCLAW_BUILDER_NAME   Buildx builder名称 (默认: openclaw-cross-builder)

示例:
  # 构建arm64镜像
  $(basename "$0")

  # 构建amd64镜像
  OPENCLAW_TARGET_ARCH=amd64 $(basename "$0")

  # 自定义镜像名称和标签
  OPENCLAW_IMAGE=myapp OPENCLAW_TAG=v1.0.0 $(basename "$0")

EOF
}

check_prerequisites() {
    echo "==> 检查依赖..."
    
    if ! command -v docker &> /dev/null; then
        echo "错误: Docker未安装"
        exit 1
    fi
    
    if ! docker buildx version &> /dev/null; then
        echo "错误: Docker Buildx不可用，请确保Docker版本支持buildx"
        exit 1
    fi
    
    if ! docker info 2>/dev/null | grep -q "platforms"; then
        echo "警告: 无法验证Docker平台支持"
    fi
}

setup_builder() {
    echo "==> 设置Buildx builder: $BUILDER_NAME"
    
    if docker buildx inspect "$BUILDER_NAME" &> /dev/null; then
        echo "    Builder '$BUILDER_NAME' 已存在"
    else
        echo "    创建新的builder实例..."
        docker buildx create \
            --name "$BUILDER_NAME" \
            --driver docker-container \
            --driver-opt image=moby/buildkit:latest \
            --platform "linux/${TARGET_ARCH}" \
            --use
    fi
    
    docker buildx use "$BUILDER_NAME"
    
    echo "    启动builder..."
    docker buildx inspect --bootstrap
}

build_and_export() {
    echo "==> 构建镜像: ${FULL_IMAGE_NAME}"
    echo "    目标平台: linux/${TARGET_ARCH}"
    echo "    Dockerfile: $ROOT_DIR/Dockerfile"
    
    mkdir -p "$OUTPUT_DIR"
    
    local platform="linux/${TARGET_ARCH}"
    
    echo "    开始构建..."
    docker buildx build \
        --platform "$platform" \
        --tag "$FULL_IMAGE_NAME" \
        --output type=docker,dest="$TAR_PATH" \
        --file "$ROOT_DIR/Dockerfile" \
        --build-arg OPENCLAW_DOCKER_APT_UPGRADE=1 \
        "$ROOT_DIR"
    
    echo "==> 构建完成"
}

show_result() {
    echo ""
    echo "========================================="
    echo "构建成功!"
    echo "========================================="
    echo "镜像名称: ${FULL_IMAGE_NAME}"
    echo "导出文件: ${TAR_PATH}"
    echo "文件大小: $(du -h "$TAR_PATH" | cut -f1)"
    echo ""
    echo "在arm64设备上加载镜像:"
    echo "  docker load -i ${TAR_FILENAME}"
    echo ""
    echo "运行容器:"
    echo "  docker run -d -p 18789:18789 ${FULL_IMAGE_NAME}"
    echo ""
}

main() {
    if [[ "${1:-}" == "-h" ]] || [[ "${1:-}" == "--help" ]]; then
        usage
        exit 0
    fi
    
    echo "========================================="
    echo "OpenClaw 跨平台Docker镜像构建"
    echo "========================================="
    echo "主机架构: $(uname -m)"
    echo "目标架构: ${TARGET_ARCH}"
    echo "========================================="
    echo ""
    
    check_prerequisites
    setup_builder
    build_and_export
    show_result
}

main "$@"
