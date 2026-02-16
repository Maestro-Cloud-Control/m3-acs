describe command('java -version') do
  its('stderr') { should match /openjdk/ }
end