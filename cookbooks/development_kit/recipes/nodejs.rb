#
# Cookbook:: development_kit
# Recipe:: nodejs
#
# Copyright:: 2024, All Rights Reserved.

include_recipe "nodejs"
include_recipe "nodejs::npm"

# # ======== #
# # Packages # 
# # ======== #

# npm_package 'express'

# npm_package 'async' do
#   version '0.6.2'
# end

# npm_package 'request' do
#   url 'github mikeal/request'
# end

# npm_package 'grunt' do
#   path '/home/random/grunt'
#   json true
#   user 'random'
#   node_env 'staging'
# end

# npm_package 'my_private_module' do
#   path '/home/random/myproject' # The root path to your project, containing a package.json file
#   json true
#   npm_token '12345-abcde-e5d4c3b2a1'
#   user 'random'
#   options ['--production'] # Only install dependencies. Skip devDependencies
# end