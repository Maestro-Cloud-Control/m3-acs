#
# Cookbook:: strapiio
# Recipe:: install_strapi
# Copyright:: 2025, All Rights Reserved.

# Create strapi user and group with dynamic UID/GID
user 'strapi' do
  home '/home/strapi'
  shell '/bin/bash'
  manage_home true
  action :create
end

# Add strapi user to sudo group for necessary operations
group 'sudo' do
  members ['strapi']
  append true
  action :modify
end

# Install Node.js and npm / git if not already installed
# Add NodeSource repository for Node.js 22

packages = %w(nodejs libnode-dev npm)

# Remove any existing Node.js and npm packages to avoid conflicts
packages.each do |pkg|
  package pkg do
    action :purge
    ignore_failure true
  end
end

# Clean up any existing npm cache directories to avoid permission issues
execute 'Clean npm cache directories' do
  command 'rm -rf /home/strapi/.npm /root/.npm'
  ignore_failure true
end

# Install Node.js 22 and npm
execute 'Add NodeSource Node.js 22 repo' do
  command 'curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -'
  live_stream true
  not_if 'node -v | grep "^v22\."'
end

package 'nodejs' do
  action :install
  not_if 'node -v | grep "^v22\."'
end

# Ensure npm directories are properly owned by strapi user
execute 'Clean and setup npm directories for strapi user' do
  command <<-EOH
    rm -rf /home/strapi/.npm
    mkdir -p /home/strapi/.npm
    chown -R strapi:strapi /home/strapi/.npm
  EOH
end

# Set npm config to use strapi user home directory
execute 'Configure npm for strapi user' do
  command <<-EOH
    npm config set cache /home/strapi/.npm/_cache
    npm config set prefix /home/strapi/.npm-global
  EOH
  user 'strapi'
  cwd '/home/strapi'
  environment 'HOME' => '/home/strapi'
end

# Add npm global bin to PATH for the strapi user
execute 'Add npm global bin to PATH' do
  command <<-EOH
    echo 'export PATH="/home/strapi/.npm-global/bin:$PATH"' >> /home/strapi/.bashrc
  EOH
  user 'strapi'
  not_if "grep -q 'npm-global/bin' /home/strapi/.bashrc"
end

# Create Strapi hidden directory
directory '/home/strapi/.strapi' do
  owner 'strapi'
  group 'strapi'
  mode '0755'
  action :create
end

template '/home/strapi/.strapi/.env' do
  source 'env.erb'
  owner 'strapi'
  group 'strapi'
  mode '0644'
  variables(
    db_host: node['metadata']['strapiio']['db_host'],
    db_port: node['metadata']['strapiio']['db_port'],
    db_name: node['metadata']['strapiio']['db_name'],
    db_username: node['metadata']['strapiio']['db_user'],
    db_password: node['metadata']['strapiio']['db_password']
  )
end

package 'git' do
  action :install
end

if node['metadata']['strapiio']['git_url'] != '-'
  template '/home/strapi/.strapi/update_cms.sh' do
    source 'update_cms.sh.erb'
    owner 'strapi'
    group 'strapi'
    mode '0755'
    variables(
      git_url: node['metadata']['strapiio']['git_url']
    )
  end

  bash "Clone Strapi project" do
    user 'strapi'
    cwd '/home/strapi/.strapi'
    live_stream true
    environment({
      'GIT_USERNAME' => node['metadata']['strapiio']['git_username'],
      'GIT_TOKEN' => node['metadata']['strapiio']['git_token'],
      'BRANCH' => node['metadata']['strapiio']['git_branch']
    })
    code <<-EOH
      ./update_cms.sh "$GIT_USERNAME" "$GIT_TOKEN" "$BRANCH"
    EOH
  end
end
