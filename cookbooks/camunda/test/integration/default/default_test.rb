describe 'camunda::default' do

	describe package('openjdk-11-jdk') do
		it { should be_installed }
	end

	describe package('git') do
		it { should be_installed }
	end

	describe package('curl') do
		it { should be_installed }
	end

	describe user('tomcat') do
		it { should exist }
		its('shell') { should eq '/bin/false' }
	end

	describe group('tomcat') do
		it { should exist }
		its('members') { should include 'tomcat' }
	end

	describe directory('/opt/tomcat') do
		it { should exist }
		it { should be_owned_by 'tomcat' }
		it { should be_grouped_into 'tomcat' }
		its('mode') { should cmp '0755' }
	end

	describe file('/tmp/camunda.tar.gz') do
		it { should exist }
		it { should be_readable.by('others') }
	end

	describe file('/opt/tomcat/conf/tomcat-users.xml') do
		it { should exist }
		it { should be_owned_by 'tomcat' }
		it { should be_grouped_into 'tomcat' }
		its('mode') { should cmp '0644' }
	end

	%w(manager host-manager).each do |webapp|
		describe file("/opt/tomcat/webapps/#{webapp}/META-INF/context.xml") do
			it { should exist }
			it { should be_owned_by 'tomcat' }
			it { should be_grouped_into 'tomcat' }
			its('mode') { should cmp '0644' }
		end
	end

	describe systemd_service('tomcat.service') do
		it { should be_installed }
		it { should be_enabled }
		it { should be_running }
	end
end