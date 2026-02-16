require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'sqs_acs::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = ''
    end.converge(described_recipe)
  end

  it 'makes apt update' do
    expect(chef_run).to run_execute('apt update')
  end

  it 'includes recipes' do
    expect(chef_run).to include_recipe('rabbitmq::esl_erlang_package')
    expect(chef_run).to include_recipe('rabbitmq::default')
    expect(chef_run).to include_recipe('rabbitmq::management_ui')
    expect(chef_run).to include_recipe('sqs_acs::ssl')
  end

  it 'creates rabbitmq user' do
    expect(chef_run).to add_rabbitmq_user('admin').with(
      password: 'admin'
    )
  end

  it 'sets admin tag to user' do
    expect(chef_run).to run_execute('rabbitmq').with(
      user: 'rabbitmq',
      command: 'rabbitmqctl set_user_tags admin administrator'
    )
  end
end
