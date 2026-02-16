describe 'minio::default' do
	describe port(8080) do
		it { should be_listening }
	end

	describe service('minio') do
		it { should be_installed }
		it { should be_enabled }
		it { should be_running }
	end

	describe http('http://localhost:8080/minio/login') do
		its('status') { should eq 403 }
	end
end