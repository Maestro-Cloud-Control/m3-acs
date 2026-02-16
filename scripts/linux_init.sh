#!/bin/bash
mkdir -p /var/log/init_scripts
mkdir -p /var/log/user_scripts
mkdir -p /var/log/cinc

initLog="/var/log/init_scripts/init_$(date +"%Y_%m_%d_%I_%M_%p").log"
userScriptLog="/var/log/user_scripts/user.log"

exec >"$initLog" 2>&1
set -x
set -e

#--------------------------------------------------------------------------
# Variables
#--------------------------------------------------------------------------
CINC_CLIENT_VER="18.7.10"

CONF_URL=@VAR_CONFIG_URL
VIRT_TYPE=@VAR_VIRT_TYPE
NODENAME=@VAR_NODENAME
ACS_ENABLE=@VAR_ACS_ENABLE
CHEF_PROJECT=@VAR_PROJECT_CHEF
CHEF_SRV=@VAR_CHEF_SERVER
CHEF_ENV=@VAR_CHEF_ENV
CHEF_ORG=@VAR_CHEF_ORG_NAME
USER_SCRIPT='@VAR_USER_SCRIPT'
NOTIF_URL=@VAR_NOTIF_URL
# STORAGE_URL=@VAR_STORAGE_URL 
CHEF_CERTS_URL=@VAR_CHEF_CERTS_URL

if [[ "$NODENAME" == "@VAR"* ]]; then
  NODENAME=$(TOKEN=$(curl -sX PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600") && curl -sH "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
fi

# CHEF_HANDLER_URL="$STORAGE_URL/chef/start_handler.rb?name=$NODENAME"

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
# Update /etc/hosts with required host entries
#--------------------------------------------------------------------------
grep -qF "192.168.100.9 mcc-idp.az.syndicate.team" /etc/hosts || echo "192.168.100.9 mcc-idp.az.syndicate.team" >> /etc/hosts
grep -qF "192.168.100.13 cinc-idp.az.syndicate.team" /etc/hosts || echo "192.168.100.13 cinc-idp.az.syndicate.team" >> /etc/hosts

#--------------------------------------------------------------------------
# Enable auto configuration
#--------------------------------------------------------------------------
if [ "$ACS_ENABLE" == "true" ] && [ ! -f '/etc/cinc/client.pem' ]; then
    rm -rf /etc/cinc/
    #--------------------------------------------------------------------------
    # Download and Install cinc-client
    #--------------------------------------------------------------------------

    # official Chef Software Install Script -> https://docs.chef.io/chef_install_script/
    curl -Lk --retry 3 --retry-delay 5 --max-time 15 https://omnitruck.cinc.sh/install.sh | bash -s -- -v "$CINC_CLIENT_VER"
    mkdir -p /var/log/cinc/ /etc/epconfig /etc/cinc/ /etc/cinc/trusted_certs/
    
    #--------------------------------------------------------------------------
    # Download and store $CHEF_ORG-validator.pem and Chef-Server certificate
    #--------------------------------------------------------------------------
    result_code=$(curl -k --retry 3 --retry-delay 5 --max-time 15 -w "%{http_code}" -o certsbundle -s "$CHEF_CERTS_URL/$NODENAME")
    counter=0
    while [[ "$result_code" != "200" && $counter -lt 3 ]]; do
        sleep 60
        counter=$((counter + 1))
        result_code=$(curl -k --retry 3 --retry-delay 5 --max-time 15 -w "%{http_code}" -o certsbundle -s "$CHEF_CERTS_URL/$NODENAME")
    done
    
    # awk '{print $0 > "/etc/cinc/file" NR}' RS='\\;' certsbundle
    awk -v RS=';' '{print > "/etc/cinc/file" NR}' certsbundle
    rm certsbundle
    mv /etc/cinc/file1 /etc/cinc/$CHEF_ORG-validator.pem
    mv /etc/cinc/file2 /etc/cinc/secret

    chmod 600 /etc/cinc/$CHEF_ORG-validator.pem
    chmod 600 /etc/cinc/secret
    chown root:root /etc/cinc/$CHEF_ORG-validator.pem
    chown root:root /etc/cinc/secret
    
    #--------------------------------------------------------------------------
    # Create role.json and client.rb
    #--------------------------------------------------------------------------
    echo "{ \"run_list\": [ \"role[base]\" ] }" >/etc/cinc/role.json

    cat << EOF >> /etc/cinc/client.rb
chef_server_url "https://$CHEF_SRV/organizations/$CHEF_ORG"
node_name  "$NODENAME"
log_location "/var/log/cinc/client.log"
log_level  :info
validation_client_name "$CHEF_ORG-validator"
validation_key "/etc/cinc/$CHEF_ORG-validator.pem"
verify_api_cert true
encrypted_data_bag_secret "/etc/cinc/secret"

begin
  require "/etc/cinc/start_handler.rb"
  start_handlers << Chef::EpHandler::StartHandler.new()
rescue LoadError => e
  Chef::Log.warn e
end
EOF

    [ "$CHEF_PROJECT" == "false" ] && echo "environment  \"$CHEF_ENV\"" >>/etc/cinc/client.rb

    #--------------------------------------------------------------------------
    # Create Scheduler to run cinc-client and Run it - commented due to duplication below (timer)
    #--------------------------------------------------------------------------
    #delay=$((RANDOM % 4 + 4))
    #echo "*/$delay * * * * /usr/bin/cinc-client --once" | crontab -
    #sleep 20

    if [ "$CHEF_PROJECT" = "false" ]; then
        echo "{\"eporch2\":{\"api_path\":\"$CONF_URL\"},\"run_list\":[\"role[base]\"],\"chef_environment\":\"$CHEF_ENV\"}" >/etc/cinc/data.json
    else
        echo "{\"eporch2\":{\"api_path\":\"$CONF_URL\"},\"run_list\":[\"role[base]\"]}" >/etc/cinc/data.json
    fi

    # curl -sS "$CHEF_HANDLER_URL" -o "/etc/cinc/start_handler.rb"

    # delay=$((RANDOM % 4 + 4))
    delay=$((RANDOM % 5 + 25))

        cat > /etc/systemd/system/cinc-client-run.service << EOF
[Unit]
Description=Run cinc-client once
[Service]
Type=simple
ExecStart=/bin/bash -c "/usr/bin/cinc-client -j /etc/cinc/data.json --once --chef-license accept"
ExecStartPost=/bin/systemctl enable --now cinc-client-repeated.timer

[Install]
WantedBy=multi-user.target
EOF

    cat > /etc/systemd/system/cinc-client-run.timer << EOF
[Unit]
Description=Execute cinc-client every time after boot

[Timer]
OnActiveSec=1
Unit=cinc-client-run.service

[Install]
WantedBy=timers.target
EOF

    cat > /etc/systemd/system/cinc-client-repeated.service << EOF
[Unit]
Description=Run cinc-client
[Service]
Type=simple 
ExecStart=/bin/bash -c "/usr/bin/cinc-client --once"

[Install]
WantedBy=multi-user.target
EOF

    cat > /etc/systemd/system/cinc-client-repeated.timer << EOF
[Unit]
Description=Run cinc-client every $delay minutes

[Timer]
OnBootSec=3min
OnUnitActiveSec=${delay}min
Unit=cinc-client-repeated.service

[Install]
WantedBy=timers.target
EOF
    systemctl daemon-reload
    systemctl start cinc-client-run.timer    
    systemctl enable cinc-client-run.timer  
    systemctl enable cinc-client-repeated.timer
fi

#--------------------------------------------------------------------------
# If User script exist
#--------------------------------------------------------------------------
if [[ "$USER_SCRIPT" != "@VAR"* ]]; then
    ((ITER = 0))
    mkdir -p /var/log/user_scripts
    IFS=';' read -ra user_scripts <<< "$USER_SCRIPT"
    for script_str in "${user_scripts[@]}"
    do
        IFS=':' read -ra script <<< "$script_str"
        IFS='#' read -ra params <<< "${script[1]}"
        cat > /etc/systemd/system/USER_SCRIPT$ITER.service << EOF
[Unit]
Description=Install USER_SCRIPT$ITER
[Service]
Type=simple
ExecStart=/bin/bash -c "/bin/bash -s ${params[@]} < <(/usr/bin/curl -o - $CONF_URL${script[0]}) >>$userScriptLog 2>&1"


[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/USER_SCRIPT$ITER.timer << EOF
[Unit]
Description=Execute every time after boot
After=sshd.service
Requires=sshd.service

[Timer]
OnActiveSec=20
Unit=USER_SCRIPT$ITER.service

[Install]
WantedBy=multi-user.target
EOF
        systemctl start USER_SCRIPT$ITER.timer
    ((ITER=ITER+1))
    done
fi

if [[ "$USER_SCRIPT" != "@VAR"* ]]; then
    sleep 120
    ((ITER = 0))
    for script_str in "${user_scripts[@]}"
    do
       rm -f /etc/systemd/system/USER_SCRIPT$ITER.timer
       rm -f /etc/systemd/system/USER_SCRIPT$ITER.service
       ((ITER=ITER+1))
    done
   systemctl daemon-reload
fi

cat >/etc/logrotate.d/custom_logs <<'EOF'
/var/log/user_scripts/user.log {
    daily
    rotate 5
    compress
    missingok
    notifempty
}

/var/log/cinc/client.log {
    daily
    rotate 7
    compress
    missingok
    notifempty
}
EOF
