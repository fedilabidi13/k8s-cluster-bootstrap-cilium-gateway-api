#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# check.sh — verifies the pre-configured environment on each node
# Usage:  vagrant ssh <node> -- bash /vagrant/check.sh
# ---------------------------------------------------------------------------

PASS=0
FAIL=0
ERRORS=()

check() {
    local desc="$1"
    shift
    if "$@" >/dev/null 2>&1; then
        printf "  ✓ %s\n" "$desc"
        ((PASS++))
    else
        printf "  ✗ %s\n" "$desc"
        ERRORS+=("$desc")
        ((FAIL++))
    fi
}

check_output() {
    # check_output <desc> <expected> <command...>
    local desc="$1"
    local expected="$2"
    shift 2
    local actual
    actual=$("$@" 2>/dev/null)
    if [[ "$actual" == *"$expected"* ]]; then
        printf "  ✓ %s  (%s)\n" "$desc" "$actual"
        ((PASS++))
    else
        printf "  ✗ %s  (got: '%s', expected to contain: '%s')\n" "$desc" "$actual" "$expected"
        ERRORS+=("$desc")
        ((FAIL++))
    fi
}

echo "============================================================"
echo "  Node: $(hostname)"
echo "============================================================"

# ── binaries ────────────────────────────────────────────────────
echo ""
echo "[ binaries ]"
check "containerd"   command -v containerd
check "kubeadm"      command -v kubeadm
check "kubelet"      command -v kubelet
check "kubectl"      command -v kubectl
check "helm"         command -v helm
check "cilium-cli"   command -v cilium

# ── versions (just confirm they run without error) ──────────────
echo ""
echo "[ versions ]"
check_output "containerd version"  "containerd"   containerd --version
check_output "kubeadm version"     "kubeadm"      kubeadm version
check_output "kubelet version"     "Kubernetes"   kubelet --version
check_output "kubectl version"     "Client Version"  kubectl version --client
check_output "helm version"        "v3"           helm version --short
check_output "cilium-cli version"  "cilium"       cilium version --client

# ── containerd service ──────────────────────────────────────────
echo ""
echo "[ containerd service ]"
check "containerd running"         systemctl is-active --quiet containerd
check "SystemdCgroup = true"       grep -q "SystemdCgroup = true" /etc/containerd/config.toml

# ── networking prereqs ──────────────────────────────────────────
echo ""
echo "[ kernel / sysctl ]"
check "br_netfilter loaded"        lsmod | grep -q br_netfilter
check_output "bridge-nf-call-iptables = 1"   "1"   cat /proc/sys/net/bridge/bridge-nf-call-iptables
check_output "bridge-nf-call-ip6tables = 1"  "1"   cat /proc/sys/net/bridge/bridge-nf-call-ip6tables
check_output "ip_forward = 1"               "1"   cat /proc/sys/net/ipv4/ip_forward

# ── swap ────────────────────────────────────────────────────────
echo ""
echo "[ swap ]"
check "swap disabled"  bash -c '[[ $(free -b | awk "/Swap:/{print \$2}") -eq 0 ]]'

# ── apt holds ───────────────────────────────────────────────────
echo ""
echo "[ apt holds ]"
check "kubelet held"   dpkg -l kubelet | grep -q "^ii"
check "kubeadm held"   dpkg -l kubeadm | grep -q "^ii"
check "kubectl held"   dpkg -l kubectl | grep -q "^ii"

# ── summary ─────────────────────────────────────────────────────
echo ""
echo "============================================================"
if [[ ${#ERRORS[@]} -eq 0 ]]; then
    printf "  PASS — all %d checks passed\n" "$PASS"
else
    printf "  FAIL — %d passed, %d failed:\n" "$PASS" "$FAIL"
    for e in "${ERRORS[@]}"; do
        printf "           ✗ %s\n" "$e"
    done
fi
echo "============================================================"

exit "${FAIL:-0}"