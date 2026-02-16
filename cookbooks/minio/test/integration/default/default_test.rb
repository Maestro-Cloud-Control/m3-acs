describe 'minio::default' do
	describe port(9000) do
		it { should be_listening }
	end

	describe service('minio') do
		it { should be_installed }
		it { should be_enabled }
		it { should be_running }
	end

	describe http('http://localhost/', ssl_verify: false) do
		its('status') { should eq 200 }
	end
end
