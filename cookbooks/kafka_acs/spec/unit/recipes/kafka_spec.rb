# Test SSL Configuration
describe 'SSL Configuration Tests' do
  context 'when SSL is enabled' do
    it 'should create certificate files' do
      expect(file('/etc/kafka/ssl/kafka-server.keystore.jks')).to exist
      expect(file('/etc/kafka/ssl/kafka-server.truststore.jks')).to exist
      expect(file('/etc/kafka/ssl/kafka-ca.crt')).to exist
    end

    it 'should configure server.properties with SSL' do
      expect(file('/opt/kafka/config/server.properties'))
        .to contain('listeners=PLAINTEXT://:9092,SSL://:9093')
      expect(file('/opt/kafka/config/server.properties'))
        .to contain('ssl.keystore.location=/etc/kafka/ssl/kafka-server.keystore.jks')
    end
  end

  context 'when data volume is enabled' do
    it 'should use mounted data directory' do
      expect(file('/mnt/kafka/kafka-logs')).to be_directory
      expect(file('/opt/kafka/config/server.properties'))
        .to contain('log.dirs=/mnt/kafka/kafka-logs')
    end
  end
end