#!/bin/bash
#
# Cluster init configuration script
#

execution=1

cluster_key="/home/opc/cluster.key"
ansible_key="/home/opc/id_rsa"
known_hosts="/home/opc/known_hosts"
ssh_options="-i ${cluster_key} -o StrictHostKeyChecking=no -o UserKnownHostsFile=${known_hosts}"
ansible_venv="/home/opc/ansible-venv"
ansible_runner=()

set_ansible_runner() {
  if command -v ansible-playbook >/dev/null 2>&1 ; then
    ansible_runner=("$(command -v ansible-playbook)")
  elif [ -e "${ansible_venv}/bin/python" ] && "${ansible_venv}/bin/python" -m ansible.cli.playbook --version >/dev/null 2>&1 ; then
    ansible_runner=("${ansible_venv}/bin/python" -m ansible.cli.playbook)
  else
    ansible_runner=()
  fi
}

if command -v cloud-init >/dev/null 2>&1 ; then
  echo "cloud-init status on bastion:"
  cloud-init status --long || true
fi


source /etc/os-release

repo=""
packages=()

if [ "$ID" == "ol" ] ; then
  case "${VERSION_ID%%.*}" in
    9)
      repo="ol9_developer_EPEL"
      packages=(ansible-core python3-netaddr)
      ;;
    8)
      repo="ol8_developer_EPEL"
      packages=(ansible python3-netaddr)
      ;;
    *)
      repo="ol7_developer_EPEL"
      packages=(ansible python-netaddr)
      ;;
  esac
elif [ "$ID" == "centos" ] ; then
  repo="epel"
  packages=(ansible python-netaddr)
fi

# to ensure existing enabled repos are available.
if [ "$ID" == "ol" ] && command -v osms >/dev/null 2>&1 ; then
  sudo osms unregister
fi

# Install ansible and other required packages

set_ansible_runner

if [ ${#ansible_runner[@]} -eq 0 ] && [ ${#packages[@]} -gt 0 ] ; then
  if command -v rpm-ostree >/dev/null 2>&1 && yum --version 2>/dev/null | grep -q "yumdnf-rpmostree" ; then
    sudo rpm-ostree install --apply-live --allow-inactive --idempotent -y "${packages[@]}" || true
  else
    repo_args=()
    if [ -n "$repo" ] ; then
      repo_args=(--enablerepo="$repo")
    fi
    sudo yum "${repo_args[@]}" makecache
    sudo yum "${repo_args[@]}" install -y "${packages[@]}"
  fi
fi

set_ansible_runner

if [ ${#ansible_runner[@]} -eq 0 ] ; then
  python3 -m venv --system-site-packages "${ansible_venv}"
  "${ansible_venv}/bin/python" -m pip install --disable-pip-version-check --progress-bar off --upgrade pip
  "${ansible_venv}/bin/python" -m pip install --disable-pip-version-check --progress-bar off 'ansible-core<2.16' netaddr
fi

set_ansible_runner

if [ ${#ansible_runner[@]} -eq 0 ] ; then
  echo "ERROR: ansible-playbook is not installed on the bastion host and virtualenv setup failed." >&2
  exit 1
fi

#
# A little waiter function to make sure all the nodes are up before we start configure 
#

echo "Waiting for SSH to come up" 

for host in $(cat /tmp/hosts) ; do
  r=0 
  echo "validating connection to: ${host}"
  while ! ssh ${ssh_options} opc@${host} uptime ; do

	if [[ $r -eq 10 ]] ; then 
		  execution=0
		  continue
	fi 
        
	echo "Still waiting for ${host}"

	sleep 60 
	r=$(($r + 1))
  done
done

#
# Ansible will take care of key exchange and learning the host fingerprints, but for the first time we need
# to disable host key checking. 

if [ -f /etc/ansible/ansible.cfg ] ; then
  sudo sed -i 's/^forks.*/forks = 128/' /etc/ansible/ansible.cfg
fi

#
if [[ $execution -eq 1 ]] ; then
  ANSIBLE_HOST_KEY_CHECKING=False "${ansible_runner[@]}" /home/opc/playbooks/site.yml -i /home/opc/playbooks/inventory --private-key "${ansible_key}"
else

	cat <<- EOF > /etc/motd
	At least one of the cluster nodes has been innacessible during installation. Please validate the hosts and re-run: 
	ANSIBLE_HOST_KEY_CHECKING=False ${ansible_runner[*]} /home/opc/playbooks/site.yml -i /home/opc/playbooks/inventory --private-key ${ansible_key}
EOF

fi 
