#!/bin/bash

set -e

OS=""
DISTRO=""
COLOR_RED='\033[0;31m'
COLOR_GREEN='\033[0;32m'
COLOR_YELLOW='\033[1;33m'
COLOR_BLUE='\033[0;34m'
COLOR_NC='\033[0m'

log_info() {
    echo -e "${COLOR_BLUE}[INFO]${COLOR_NC} $1"
}

log_success() {
    echo -e "${COLOR_GREEN}[SUCCESS]${COLOR_NC} $1"
}

log_error() {
    echo -e "${COLOR_RED}[ERROR]${COLOR_NC} $1"
}

log_warning() {
    echo -e "${COLOR_YELLOW}[WARNING]${COLOR_NC} $1"
}

detect_os() {
    case "$(uname -s)" in
        Linux*)     OS="Linux";;
        Darwin*)    OS="Mac";;
        CYGWIN*)    OS="Windows";;
        MINGW*)     OS="Windows";;
        *)          OS="UNKNOWN";;
    esac

    if [ "$OS" = "Linux" ]; then
        if [ -f /etc/os-release ]; then
            . /etc/os-release
            DISTRO="$ID"
        else
            log_error "Unable to detect Linux distribution"
            exit 1
        fi
    fi
}

install_rust() {
    log_info "Checking Rust installation..."

    if command -v rustc &> /dev/null; then
        log_success "Rust is already installed"
        rustc --version
        return
    fi

    log_info "Installing Rust..."
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y

    source "$HOME/.cargo/env"
    log_success "Rust installed successfully"
    rustc --version
}

install_wasm_tools() {
    log_info "Installing wasm-pack..."

    if command -v wasm-pack &> /dev/null; then
        log_success "wasm-pack is already installed"
        return
    fi

    cargo install wasm-pack
    log_success "wasm-pack installed successfully"
}

install_wasm_target() {
    log_info "Installing wasm32 target..."
    rustup target add wasm32-unknown-unknown
    log_success "wasm32 target installed successfully"
}

install_linux_deps() {
    log_info "Installing dependencies for $DISTRO..."

    case "$DISTRO" in
        ubuntu|debian)
            log_info "Running apt update..."
            sudo apt update

            log_info "Installing general prerequisites..."
            sudo apt install -y curl git build-essential libssl-dev pkg-config

            log_info "Installing Protobuf..."
            sudo apt install -y protobuf-compiler libprotobuf-dev

            log_info "Installing clang toolchain..."
            sudo apt-get install -y \
                clang-format clang-tidy clang-tools clang clangd \
                libc++-dev libc++1 libc++abi-dev libc++abi1 \
                libclang-dev libclang1 liblldb-dev libllvm-ocaml-dev \
                libomp-dev libomp5 lld lldb llvm-dev llvm-runtime \
                llvm python3-clang

            log_success "Linux dependencies installed successfully"
            ;;
        fedora|rhel|centos)
            log_info "Running dnf/yum update..."
            sudo dnf update -y || sudo yum update -y

            log_info "Installing general prerequisites..."
            sudo dnf install -y curl git @development-tools openssl-devel pkg-config || \
            sudo yum install -y curl git gcc gcc-c++ make openssl-devel pkg-config

            log_info "Installing Protobuf..."
            sudo dnf install -y protobuf-compiler protobuf-devel || \
            sudo yum install -y protobuf-compiler protobuf-devel

            log_info "Installing clang toolchain..."
            sudo dnf install -y clang llvm-devel libomp-devel || \
            sudo yum install -y clang llvm-devel libomp-devel

            log_success "Linux dependencies installed successfully"
            ;;
        arch)
            log_info "Running pacman update..."
            sudo pacman -Syu

            log_info "Installing general prerequisites..."
            sudo pacman -S --noconfirm curl git base-devel openssl pkg-config

            log_info "Installing Protobuf..."
            sudo pacman -S --noconfirm protobuf

            log_info "Installing clang toolchain..."
            sudo pacman -S --noconfirm clang llvm libomp

            log_success "Linux dependencies installed successfully"
            ;;
        *)
            log_warning "Unsupported Linux distribution: $DISTRO"
            log_warning "Please install the following manually:"
            echo "  - curl, git, build-essential/gcc, libssl-dev, pkg-config"
            echo "  - protobuf-compiler, libprotobuf-dev"
            echo "  - clang, llvm-dev, libomp-dev"
            ;;
    esac
}

install_macos_deps() {
    log_info "Installing dependencies for macOS..."

    if ! command -v brew &> /dev/null; then
        log_error "Homebrew is not installed. Please install Homebrew first:"
        echo "  /bin/bash -c \"\$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\""
        exit 1
    fi

    log_info "Running brew update..."
    brew update

    log_info "Installing Protobuf..."
    brew install protobuf

    log_info "Installing LLVM..."
    brew install llvm

    log_info "Installing wasm-pack requirements..."
    brew install pkg-config

    log_info "Setting up LLVM environment..."
    LLVM_PATH=$(brew --cellar llvm)
    LLVM_VERSION=$(ls $LLVM_PATH | sort -V | tail -1)
    LLVM_FULL_PATH="$LLVM_PATH/$LLVM_VERSION"

    cat >> "$HOME/.zprofile" << EOF

# LLVM configuration for rusty-kaspa
export PATH="$LLVM_FULL_PATH/bin:\$PATH"
export LDFLAGS="-L$LLVM_FULL_PATH/lib"
export CPPFLAGS="-I$LLVM_FULL_PATH/include"
export AR=$LLVM_FULL_PATH/bin/llvm-ar
EOF

    source "$HOME/.zprofile"
    log_success "macOS dependencies installed successfully"
}

install_windows_deps() {
    log_warning "Windows detected. Please install dependencies manually:"
    echo ""
    echo "1. Install Git: https://gitforwindows.org/"
    echo ""
    echo "2. Install Protocol Buffers:"
    echo "   https://github.com/protocolbuffers/protobuf/releases/download/v21.10/protoc-21.10-win64.zip"
    echo "   Add the bin directory to your PATH"
    echo ""
    echo "3. Install LLVM 15:"
    echo "   https://github.com/llvm/llvm-project/releases/download/llvmorg-15.0.6/LLVM-15.0.6-win64.exe"
    echo "   Add the bin directory (C:\\Program Files\\LLVM\\bin) to PATH"
    echo "   Set LIBCLANG_PATH environment variable to the bin directory"
    echo "   Copy or rename LLVM_AR.exe to AR.exe in the LLVM bin directory"
    echo ""
    echo "After installing these prerequisites, run this script again."
    exit 0
}

verify_installations() {
    log_info "Verifying installations..."

    if ! command -v rustc &> /dev/null; then
        log_error "Rust is not installed"
        exit 1
    fi

    if ! command -v cargo &> /dev/null; then
        log_error "Cargo is not installed"
        exit 1
    fi

    if ! command -v git &> /dev/null; then
        log_error "Git is not installed"
        exit 1
    fi

    log_success "All required tools are installed"
    echo ""
    rustc --version
    cargo --version
    git --version
}

clone_repo() {
    local repo_url="https://github.com/kaspanet/rusty-kaspa"
    local repo_dir="rusty-kaspa"

    if [ -d "$repo_dir" ]; then
        log_info "Repository already exists at $repo_dir"
        return
    fi

    log_info "Cloning rusty-kaspa repository..."
    git clone "$repo_url" "$repo_dir"
    log_success "Repository cloned successfully"
}

main() {
    echo -e "${COLOR_BLUE}"
    echo "╔════════════════════════════════════════════════════╗"
    echo "║      Rusty Kaspa Installation Script              ║"
    echo "║      A Rust implementation of Kaspa blockchain    ║"
    echo "╚════════════════════════════════════════════════════╝"
    echo -e "${COLOR_NC}"
    echo ""

    detect_os
    log_info "Detected OS: $OS"

    if [ "$OS" = "UNKNOWN" ]; then
        log_error "Unable to detect operating system"
        exit 1
    fi

    case "$OS" in
        Linux)
            install_linux_deps
            ;;
        Mac)
            install_macos_deps
            ;;
        Windows)
            install_windows_deps
            ;;
    esac

    install_rust
    install_wasm_tools
    install_wasm_target
    verify_installations

    echo ""
    log_success "Installation complete!"
    echo ""
    echo "Next steps:"
    echo "  1. Clone the repository (if not already cloned):"
    echo "     git clone https://github.com/kaspanet/rusty-kaspa"
    echo "     cd rusty-kaspa"
    echo ""
    echo "  2. Build and run the node:"
    echo "     cargo run --release --bin kaspad"
    echo ""
    echo "  3. For more information, visit:"
    echo "     https://github.com/kaspanet/rusty-kaspa"
    echo ""
}

main "$@"
