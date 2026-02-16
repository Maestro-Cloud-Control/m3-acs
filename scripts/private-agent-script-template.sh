#!/bin/bash

# Description: 
# The script installs java and mongodb for private agent 
# it also configures a service for the private agent 
  
set -xe 



# PARAMS: 
M3_PRIVATE_AGENT_ADDRESS='M3_PRIVATE_AGENT_ADDRESS_PLACEHOLDER'
M3_RABBIT_USER_NAME='M3_RABBIT_USER_NAME_PLACEHOLDER'
M3_PRIVATE_AGENT_NAME='M3_PRIVATE_AGENT_NAME_PLACEHOLDER'
M3_RABBIT_USER_PASS='M3_RABBIT_USER_PASS_PLACEHOLDER'
M3_RABBIT_HOSTNAME='M3_RABBIT_HOSTNAME_PLACEHOLDER'
M3_API_ACCESS_KEY='M3_API_ACCESS_KEY_PLACEHOLDER' 
M3_API_SECRET_KEY='M3_API_SECRET_KEY_PLACEHOLDER' 
  
M3_RABBIT_EXCHANGE="m3api-exchange-${M3_PRIVATE_AGENT_NAME}"
M3_RABBIT_RESPONCE_QUEUE="private-agent-response-queue-${M3_PRIVATE_AGENT_NAME}" # example private-agentresponse-queue 
M3_RABBIT_SYNC_QUEUE="m3api-sync-queue-${M3_PRIVATE_AGENT_NAME}" # example private-cloudresponse-queue 
M3_RABBIT_ASYNC_QUEUE="m3api-async-queue-${M3_PRIVATE_AGENT_NAME}" # example private-audit-queue 

  
# configure log for this script execution 
LOG_FILE="private-agent_userdata-$(date +'%Y-%m-%d_%H:%M:%S').log" 
exec &> >(tee -a "$LOG_FILE") 
  
echo "export MAESTRO_HOME=/usr/local/projects/maestro" >> /etc/profile.d/m3_env.sh 
echo "export PATH=$PATH:/usr/local/bin" >> /etc/profile.d/m3_env.sh
echo "export JAVA_HOME=/usr/local/java_current" >> /etc/profile.d/jdk.sh 
echo "export PATH=\$PATH:\$JAVA_HOME/bin" >> /etc/profile.d/jdk.sh 
  
# reset /etc/profile for use variables set before 
source /etc/profile 

# install java 
cd /usr/local
wget https://corretto.aws/downloads/latest/amazon-corretto-11-x64-linux-jdk.tar.gz
tar -xvf amazon-corretto-11-x64-linux-jdk.tar.gz
ln -s "$(ls -d *amazon-corretto*/ )" java_current
source /etc/profile
/usr/local/java_current/bin/java -version

#install mongodb 
ubuntu_codename=$(lsb_release -c | cut -d':' -f2 | tr -d '[:space:]')
sudo apt-get install gnupg -y
curl -fsSL https://pgp.mongodb.com/server-4.4.asc | \
   sudo gpg -o /usr/share/keyrings/mongodb-server-4.4.gpg \
   --dearmor
echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-4.4.gpg ] https://repo.mongodb.org/apt/ubuntu $ubuntu_codename/mongodb-org/4.4 multiverse" | sudo tee /etc/apt/sources.list.d/mongodb-org-4.4.list
sudo apt update
sudo apt install mongodb-org -y
systemctl enable mongod
systemctl start mongod

# create a user maestro 
source /etc/profile
mkdir -p /usr/local/projects
! id maestro &>/dev/null && useradd -d "${MAESTRO_HOME}" -s /bin/false maestro 
# create logs and change permissions 
PRIVATE_AGENT_LOG_FILE=${MAESTRO_HOME}/maestro3/log/m3-privateagent_service.log 
PRIVATE_AGENT_SERVICE=m3-private-agent.service 
mkdir -p "${MAESTRO_HOME}"/maestro3/log 
touch "$PRIVATE_AGENT_LOG_FILE"
  
# set variables for service application 
{
    echo 'MAESTRO_SERVICE_NAME="Maestro 3 Private Agent"'
    echo "MAESTRO_M3_SERVICE_LOG=${PRIVATE_AGENT_LOG_FILE}"
    echo "MAESTRO_HOME=${MAESTRO_HOME}"
} >> "${MAESTRO_HOME}/maestro3/envVariablesForPrivateAgentService"
# move private agent to working dir
if [[ -f "$( dirname -- "$0"; )/private-agent.jar" ]]
then
    sudo mv "$( dirname -- "$0"; )/private-agent.jar" "${MAESTRO_HOME}/maestro3"
fi
chown -R maestro. "${MAESTRO_HOME}"
  
# set start params for application 
echo "START_PARAMS=\"-Dlog4j2.formatMsgNoLookups=true \
--rabbit.host=$M3_RABBIT_HOSTNAME \
--agent.webhook.host=$M3_PRIVATE_AGENT_ADDRESS \
--rabbit.username=$M3_RABBIT_USER_NAME \
--rabbit.password=$M3_RABBIT_USER_PASS \
--server.m3api.access.key=$M3_API_ACCESS_KEY \
--server.m3api.secret.key=$M3_API_SECRET_KEY \
--private.agent.name=$M3_PRIVATE_AGENT_NAME \
--private.agent.rabbit.m3api.exchange=$M3_RABBIT_EXCHANGE \
--server.m3api.response.queue.name=$M3_RABBIT_RESPONCE_QUEUE \
--private.agent.rabbit.m3api.sync.queue=$M3_RABBIT_SYNC_QUEUE \
--private.agent.rabbit.m3api.async.queue=$M3_RABBIT_ASYNC_QUEUE \
--rabbit.virtual.host=local_vhost"\" > "${MAESTRO_HOME}/maestro3/PrivateAgentStartParams"

# create service in /lib/systemd/system 
cat > /lib/systemd/system/${PRIVATE_AGENT_SERVICE} << EOF 
[Unit] 
Description="Maestro 3 Private agent" 
After=network.target 
After=syslog.target 
  
[Service] 
Type=simple 
PIDFile=/var/run/m3-private-agent.pid 
WorkingDirectory=/usr/local/projects/maestro/maestro3 
User=maestro 
PrivateTmp=yes 
  
EnvironmentFile=/usr/local/projects/maestro/maestro3/envVariablesForPrivateAgentService 
OOMScoreAdjust=-100 
  
ExecStartPre=/bin/bash -c "echo \" \$(date) \${MAESTRO_SERVICE_NAME} is started\" >> \${MAESTRO_M3_SERVICE_LOG}" 
ExecStart=/bin/bash -c "source ${MAESTRO_HOME}/maestro3/PrivateAgentStartParams && /usr/local/java_current/bin/java -jar ${MAESTRO_HOME}/maestro3/private-agent.jar -XX:+HeapDumpOnOutOfMemoryError -XX:HeapDumpPath=/tmp/myheapdump.hprof  --cron.update.vm=\\"15 0/2 * * * ?\\" \$\${START_PARAMS} >> \${MAESTRO_M3_SERVICE_LOG} 2>&1" 
ExecStopPost=/bin/bash -c "echo \" \$(date) \${MAESTRO_SERVICE_NAME} is stopped\" >> \${MAESTRO_M3_SERVICE_LOG}" 
  
[Install] 
WantedBy=multi-user.target
EOF

set +x
# reload systemctl, add service to auto start when reboot and start service 
systemctl daemon-reload 
systemctl enable ${PRIVATE_AGENT_SERVICE}
systemctl start ${PRIVATE_AGENT_SERVICE} 