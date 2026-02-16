# Chef InSpec test for recipe sqs_acs::default

# The Chef InSpec reference, with examples and extensive documentation, can be
# found at https://docs.chef.io/inspec/resources/

describe package('esl-erlang') do
  it { should be_installed }
end

describe package('rabbitmq-server') do
  it { should be_installed }
end

describe command('rabbitmq-plugins list') do
  its('stdout') { should match(/rabbitmq_management/) }
end

describe command('rabbitmqctl list_users') do
  its('stdout') { should match(/admin/) }
end
