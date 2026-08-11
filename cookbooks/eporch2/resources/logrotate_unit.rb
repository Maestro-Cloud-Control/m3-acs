#
# Cookbook Name:: eporch2
# Resource:: logrotate_unit
#
# Creates a logrotate configuration file under /etc/logrotate.d/
#
# Usage example:
#
#   logrotate_unit 'myapp' do
#     log_paths     ['/var/log/myapp/*.log']
#     frequency     'daily'
#     rotate        14
#     postrotate    'systemctl reload myapp || true'
#     action        :create
#   end
#

provides :logrotate_unit
unified_mode true

# ── Identity ──────────────────────────────────────────────────────────────────
property :config_name, String,
  name_property: true,
  description: 'Name of the drop-in file created in config_dir (e.g. "myapp" → /etc/logrotate.d/myapp)'

property :config_dir, String,
  default: '/etc/logrotate.d',
  description: 'Directory where logrotate drop-in configs live'

# ── Log paths ─────────────────────────────────────────────────────────────────
property :log_paths, [String, Array],
  required: true,
  coerce: proc { |v| Array(v) },
  description: 'One or more absolute paths (globs accepted) to the log files that should be rotated'

# ── Rotation schedule & retention ─────────────────────────────────────────────
property :frequency, [String, NilClass],
  default: nil,
  equal_to: [nil, 'hourly', 'daily', 'weekly', 'monthly', 'yearly'],
  description: 'How often logs are rotated (mutually exclusive with size)'

property :size, [String, NilClass],
  default: nil,
  description: 'Rotate when log exceeds this size, e.g. "100k", "500M", "1G" (mutually exclusive with frequency)'

property :rotate, Integer,
  default: 7,
  description: 'Number of old log files to keep'

# ── Compression ───────────────────────────────────────────────────────────────
property :compress, [true, false],
  default: true,
  description: 'Compress rotated log files with gzip'

property :delaycompress, [true, false],
  default: true,
  description: 'Postpone compression of the previous log file to the next rotation cycle'

# ── Safety flags ──────────────────────────────────────────────────────────────
property :missingok, [true, false],
  default: true,
  description: "Do not report an error if the log file is missing"

property :notifempty, [true, false],
  default: true,
  description: 'Do not rotate the log if it is empty'

# ── New-file creation after rotation ──────────────────────────────────────────
property :create, [true, false],
  default: true,
  description: 'Create a new (empty) log file immediately after rotation'

property :mode, String,
  default: '0640',
  description: 'Permission mode for the newly created log file (used when create is true)'

property :owner, String,
  default: 'root',
  description: 'Owner of the newly created log file'

property :group, String,
  default: 'root',
  description: 'Group of the newly created log file'

# ── Copy-truncate (alternative to create) ─────────────────────────────────────
property :copytruncate, [true, false],
  default: false,
  description: 'Truncate the original log file in place after copying, instead of moving it (useful when the app cannot be signalled)'

# ── Date extension ────────────────────────────────────────────────────────────
property :dateext, [true, false],
  default: false,
  description: 'Append a date extension (instead of a numeric one) to rotated files'

property :dateformat, String,
  description: 'strftime format for dateext, e.g. "-%Y%m%d" or "-%Y%m%d-%H%M%S"'

# ── su ────────────────────────────────────────────────────────────────────────
property :su_user, String,
  description: 'Rotate log files as this user (enables the su directive)'

property :su_group, String,
  description: 'Rotate log files under this group (enables the su directive; requires su_user)'

# ── Scripts ───────────────────────────────────────────────────────────────────
property :sharedscripts, [true, false],
  default: true,
  description: 'Run pre/postrotate scripts only once even when multiple log paths match'

property :prerotate, String,
  description: 'Shell command(s) to execute before rotation (multi-line strings are supported)'

property :postrotate, String,
  description: 'Shell command(s) to execute after rotation (multi-line strings are supported)'

# ── Config file ownership ─────────────────────────────────────────────────────
property :config_owner, String,
  default: 'root',
  description: 'Owner of the generated logrotate config file'

property :config_group, String,
  default: 'root',
  description: 'Group of the generated logrotate config file'

# ── Actions ───────────────────────────────────────────────────────────────────

action :create do
  template "#{new_resource.config_dir}/#{new_resource.config_name}" do
    cookbook 'eporch2'
    source   'logrotate.conf.erb'
    owner    new_resource.config_owner
    group    new_resource.config_group
    mode     '0644'
    variables(
      log_paths:     new_resource.log_paths,
      frequency:     new_resource.frequency,
      size:          new_resource.size,
      rotate:        new_resource.rotate,
      compress:      new_resource.compress,
      delaycompress: new_resource.delaycompress,
      missingok:     new_resource.missingok,
      notifempty:    new_resource.notifempty,
      create:        new_resource.create,
      mode:          new_resource.mode,
      owner:         new_resource.owner,
      group:         new_resource.group,
      copytruncate:  new_resource.copytruncate,
      dateext:       new_resource.dateext,
      dateformat:    new_resource.dateformat,
      su_user:       new_resource.su_user,
      su_group:      new_resource.su_group,
      sharedscripts: new_resource.sharedscripts,
      prerotate:     new_resource.prerotate,
      postrotate:    new_resource.postrotate
    )
    action :create
  end
end

action :delete do
  file "#{new_resource.config_dir}/#{new_resource.config_name}" do
    action :delete
  end
end
