source 'https://supermarket.chef.io'

solver :ruby, :required

Dir.glob('cookbooks/*').each do |path|
  cookbook File.basename(path), path: path
end
