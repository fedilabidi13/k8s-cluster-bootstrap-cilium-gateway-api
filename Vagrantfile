# frozen_string_literal: true

# ---------------------------------------------------------------------------
# Vagrant multi-machine setup — mirrors the client's pre-configured nodes
#
# What this replicates (per the conversation):
#   - kubeadm installed
#   - containerd installed  (as the CRI)
#   - helm installed
#   - cilium-cli installed
#   - Cilium CRDs: applied by the playbook (not here — see below)
#
# Layout:
#   k8s-control  192.168.56.10   (control plane)
#   k8s-worker1  192.168.56.11
#   k8s-worker2  192.168.56.12
# ---------------------------------------------------------------------------

CONTROL_IP  = "192.168.56.10"
WORKER_IPS  = ["192.168.56.11", "192.168.56.12"]
BOX         = "ubuntu/jammy64"       # Ubuntu 22.04 LTS
RAM         = 2048                    # 2 GB — minimum for kubeadm
CPUS        = 2

Vagrant.configure("2") do |config|
  config.vm.box = BOX

  # Disable default insecure key after first login (cleaner)
  config.ssh.insert_key = true

  # --- shared provisioner: everything the client says is "already there" ---
  shared_provision = <<~SHELL
    set -euo pipefail
    export DEBIAN_FRONTEND=noninteractive

    # ── 1. Prerequisites ─────────────────────────────────────────────────
    apt-get update -qq
    apt-get install -y -qq curl wget gpg ca-certificates software-properties-common

    # ── 2. containerd ────────────────────────────────────────────────────
    # Install via the official Docker repo (containerd standalone)
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --yes --batch --dearmor -o /etc/apt/keyrings/docker.gpg
    chmod a+r /etc/apt/keyrings/docker.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
      | tee /etc/apt/sources.list.d/docker.list > /dev/null
    apt-get update -qq
    apt-get install -y -qq containerd.io

    # Default config + systemd cgroup driver (required by kubeadm)
    mkdir -p /etc/containerd
    containerd config default > /etc/containerd/config.toml
    sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
    systemctl restart containerd
    systemctl enable containerd

    # ── 3. kubeadm + kubelet + kubectl ───────────────────────────────────
    # Official steps from https://kubernetes.io/docs/setup/production-environment/tools/kubeadm/install-kubeadm/
    mkdir -p -m 755 /etc/apt/keyrings
    curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.35/deb/Release.key \
      | gpg --yes --batch --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
    echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.35/deb/ /' \
      | tee /etc/apt/sources.list.d/kubernetes.list > /dev/null
    apt-get update -qq
    apt-get install -y -qq kubelet kubeadm kubectl
    apt-mark hold kubelet kubeadm kubectl

    # Disable swap (kubeadm requirement)
    swapoff -a
    sed -i '/swap/d' /etc/fstab

    # Enable required kernel modules & sysctl
    modprobe br_netfilter
    echo "br_netfilter" > /etc/modules-load.d/br_netfilter.conf
    printf 'net.bridge.bridge-nf-call-iptables  = 1\nnet.bridge.bridge-nf-call-ip6tables = 1\nnet.ipv4.ip_forward                 = 1\n' > /etc/sysctl.d/99-kubernetes.conf
    sysctl --system

    # ── 4. Helm ──────────────────────────────────────────────────────────
    curl -fsSL -o /tmp/get_helm.sh https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3
    chmod 700 /tmp/get_helm.sh
    /tmp/get_helm.sh

    # ── 5. cilium-cli ────────────────────────────────────────────────────
    # Use stable.txt instead of GitHub API (no rate-limiting)
    CILIUM_CLI_VERSION=$(curl -fsSL https://raw.githubusercontent.com/cilium/cilium-cli/main/stable.txt)
    curl -fsSL -o /tmp/cilium-linux-amd64.tar.gz \
      https://github.com/cilium/cilium-cli/releases/download/${CILIUM_CLI_VERSION}/cilium-linux-amd64.tar.gz
    tar -C /usr/local/bin -xzf /tmp/cilium-linux-amd64.tar.gz
    rm /tmp/cilium-linux-amd64.tar.gz
  SHELL

  # --- control-plane node ---------------------------------------------------
  config.vm.define "k8s-control" do |node|
    node.vm.hostname = "k8s-control"
    node.vm.network "private_network", ip: CONTROL_IP

    node.vm.provider :virtualbox do |vb|
      vb.name   = "k8s-control"
      vb.memory = RAM
      vb.cpus   = CPUS
    end

    # Shared provisioning (install everything)
    node.vm.provision "shell", inline: shared_provision

    # Smoke-check: confirm everything the client says is "already there"
    node.vm.provision "shell", inline: <<~SHELL
      echo "=== Control plane smoke check ==="
      kubeadm version
      helm version --short
      cilium version --client
      containerd --version
      echo "=== Ready — awaiting kubeadm init from the Ansible playbook ==="
    SHELL
  end

  # --- worker nodes ----------------------------------------------------------
  WORKER_IPS.each_with_index do |ip, idx|
    name = "k8s-worker#{idx + 1}"

    config.vm.define name do |node|
      node.vm.hostname = name
      node.vm.network "private_network", ip: ip

      node.vm.provider :virtualbox do |vb|
        vb.name   = name
        vb.memory = RAM
        vb.cpus   = CPUS
      end

      node.vm.provision "shell", inline: shared_provision
    end
  end
end