describe 'mangodb::default' do
	describe port(27017) do
		it { should be_listening }
	end

	describe service('mongod') do
		it { should be_installed }
		it { should be_enabled }
		it { should be_running }
	end

	describe http('http://localhost:27017') do
		its('status') { should eq 200 }
	end
end