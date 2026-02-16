#!/bin/bash
mkdir -p /var/log/init_scripts
mkdir -p /var/log/user_scripts
initLog="/var/log/init_scripts/init_$(date +"%Y_%m_%d_%I_%M_%p").log"
userScriptLog="/var/log/user_scripts/user_$(date +"%Y_%m_%d_%I_%M_%p").log"

exec &>> "$initLog"
set -x

#--------------------------------------------------------------------------
# Variables
#--------------------------------------------------------------------------
CHEF_CLIENT_VER=15.11.3-1

CONF_URL=@VAR_EP_ORCH_IP
VIRT_TYPE=@VAR_VIRT_TYPE
NODENAME=@VAR_NODENAME
ACS_ENABLE=@VAR_ACS_ENABLE
CHEF_PROJECT=@VAR_PROJECT_CHEF
CHEF_SRV=@VAR_CHEF_SERVER
CHEF_ENV=@VAR_CHEF_ENV
CHEF_ORG=@VAR_CHEF_ORG_NAME
SSH_USER=@VAR_SSH_USER
USER_SCRIPT=@VAR_USER_SCRIPT
NOTIF_URL=@VAR_NOTIF_URL
OS_CHECKSUM=@VAR_NOTIF_CHECKSUM
LUMINATE_SCRIPT=@VAR_LUMINATE_SCRIPT
DOWNLOAD_URL=@VAR_DOWNLOAD_URL
STORAGE_URL=@VAR_STORAGE_URL

if [[ "$NODENAME" == "@VAR"* ]]; then
    NODENAME=$(curl -sS http://169.254.169.254/latest/meta-data/instance-id)
fi

CHEF_HANDLER_URL="$STORAGE_URL/chef/start_handler.rb?name=$NODENAME"
CHEF_CERTS_URL="$DOWNLOAD_URL$NODENAME"

if [ "$ACS_ENABLE" == "true" ]; then
    orch_url=$CONF_URL
else
    orch_url=@VAR_CONFIG_URL
fi

if [[ "$LUMINATE_SCRIPT" != "@VAR"* ]]; then
    curl -sSLo - "$orch_url$LUMINATE_SCRIPT" | bash -s --
fi

serviceAction () {
if [ -e /usr/bin/systemctl ]; then
    /usr/bin/systemctl $2 $1.service
elif [ -e /bin/systemctl ]; then
    /bin/systemctl $2 $1.service
elif [ -e /usr/sbin/service ]; then
    /usr/sbin/service $1 $2
elif [ -e /sbin/service ]; then
    /sbin/service $1 $2
else
    /etc/init.d/$1 $2
fi
}

if [ ! -e /etc/ssh/sshd_config.d ]; then
    mkdir /etc/ssh/sshd_config.d
fi
echo "CASignatureAlgorithms ecdsa-sha2-nistp256,ecdsa-sha2-nistp384,ecdsa-sha2-nistp521,ssh-ed25519,rsa-sha2-512,rsa-sha2-256,ssh-rsa" > /etc/ssh/sshd_config.d/CASignatureAlgorithms.conf
serviceAction sshd reload

#--------------------------------------------------------------------------
# Enable auto configuration
#--------------------------------------------------------------------------
if [ "$ACS_ENABLE" == "true" ] && [ ! -f '/etc/chef/client.pem' ]; then
    rm -rf /etc/chef/
    #--------------------------------------------------------------------------
    # Download and Install Chef-Client
    #--------------------------------------------------------------------------

    # official Chef Software Install Script -> https://docs.chef.io/chef_install_script/
    curl -Lk --retry 3 --retry-delay 5 --max-time 15 https://omnitruck.chef.io/install.sh | bash -s -- -v "$CHEF_CLIENT_VER"
    mkdir -p /var/log/chef/ /etc/epconfig /etc/chef/ /etc/chef/trusted_certs/
    
    #--------------------------------------------------------------------------
    # Download and store $CHEF_ORG-validator.pem and Chef-Server certificate
    #--------------------------------------------------------------------------
    result_code=$(curl -k --retry 3 --retry-delay 5 --max-time 15 -w "%{http_code}" -o certsbundle -s "$CHEF_CERTS_URL")
    counter=0
    while [[ "$result_code" != "200" && $counter -lt 3 ]]; do
        sleep 60
        counter=$((counter + 1))
        result_code=$(curl -k --retry 3 --retry-delay 5 --max-time 15 -w "%{http_code}" -o certsbundle -s "$CHEF_CERTS_URL")
    done
    
    awk '{print $0 > "/etc/chef/file" NR}' RS='\\;' certsbundle
    rm certsbundle
    mv /etc/chef/file1 /etc/chef/$CHEF_ORG-validator.pem
	
    
    #--------------------------------------------------------------------------
    # Create role.json and client.rb
    #--------------------------------------------------------------------------
    echo "{ \"run_list\": [ \"role[base]\" ] }" >/etc/chef/role.json

    cat << EOF >> /etc/chef/client.rb
chef_server_url "https://$CHEF_SRV/organizations/$CHEF_ORG"
node_name  "$NODENAME"
log_location "/var/log/chef/client.log"
log_level  :info
validation_client_name "$CHEF_ORG-validator"
validation_key "/etc/chef/$CHEF_ORG-validator.pem"
verify_api_cert true

begin
  require "/etc/chef/start_handler.rb"
  start_handlers << Chef::EpHandler::StartHandler.new()
rescue LoadError => e
  Chef::Log.warn e
end
EOF
    
    [ "$CHEF_PROJECT" == "false" ] && echo "environment  \"$CHEF_ENV\"" >>/etc/chef/client.rb
    /opt/chef/bin/knife ssl fetch -c /etc/chef/client.rb
    
    if [ "$CHEF_PROJECT" = "false" ]; then
        echo "{\"eporch2\":{\"api_path\":\"$CONF_URL\"},\"run_list\":[\"role[base]\"],\"chef_environment\":\"$CHEF_ENV\"}" >/etc/chef/data.json
    else
        echo "{\"eporch2\":{\"api_path\":\"$CONF_URL\"},\"run_list\":[\"role[base]\"]}" >/etc/chef/data.json
    fi
    
    curl -sSo - "$CHEF_HANDLER_URL" > "$CHEF_BASE/start_handler.rb"
    
    /usr/bin/chef-client -j /etc/chef/data.json --once --chef-license accept &
fi

#--------------------------------------------------------------------------
# Enable if Epam
#--------------------------------------------------------------------------
if [ "$VIRT_TYPE" == "OPEN_STACK" ]; then
    #--------------------------------------------------------------------------
    # Preinstall user certs
    #--------------------------------------------------------------------------
    # if [[ "$SSH_USER" != "@VAR"* ]]; then
    #     # create default user
    #     useradd ${SSH_USER} --create-home --shell /bin/bash --user-group --skel /etc/skel
    #     curl -s http://169.254.169.254/openstack/latest/meta_data.json | grep -o '"data": "[^"]*' | grep -o '[^"]*$' >>/home/${SSH_USER}/.ssh/authorized_keys
    #     chmod 600 /home/${SSH_USER}/.ssh/authorized_keys
    #     chown ${SSH_USER}. /home/${SSH_USER} -R
    #     echo "${SSH_USER}  ALL=(ALL:ALL) NOPASSWD: ALL" >>/etc/sudoers
    # fi
    # #--------------------------------------------------------------------------
    # # Join to AD
    # #--------------------------------------------------------------------------
    # python /etc/check_meta.py
    #--------------------------------------------------------------------------
    # Confirm stating
    #--------------------------------------------------------------------------
    UUID=$(curl -s http://169.254.169.254/openstack/latest/meta_data.json | grep -o '"uuid": "[^"]*' | grep -o '[^"]*$')
    curl "${NOTIF_URL}?name=${NODENAME}&uuid=${UUID}&checksum=${OS_CHECKSUM}"
fi

#--------------------------------------------------------------------------
# If User script exist
#--------------------------------------------------------------------------
if [[ "$USER_SCRIPT" != "@VAR"* ]]; then
    mkdir -p /var/log/user_scripts
    IFS=';' read -ra user_scripts <<< "$USER_SCRIPT"
    for script_str in "${user_scripts[@]}"
    do
        IFS=':' read -ra script <<< "$script_str"
        IFS='#' read -ra params <<< "${script[1]}"
        bash -s "${params[@]}" < <(curl -L -o - "$DOWNLOAD_URL${script[0]}") &> "$userScriptLog"
    done
fi