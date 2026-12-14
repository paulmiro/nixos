require "fileutils"
require "json"
require "net/http"
require "open3"
require "socket"
require "uri"

# Only the path to cd into may ever be printed to stdout; everything else goes to stderr.

REPOS_ROOT = File.join(Dir.home, "repos")
GITHUB = "github.com"
HOST_ALIASES = {
  "gh" => GITHUB,
  "github" => GITHUB,
  "gl" => "gitlab.com",
  "gitlab" => "gitlab.com",
  "cb" => "codeberg.org",
  "codeberg" => "codeberg.org",
  "p" => "git.paulmiro.de",
}.freeze
# hosts listed here skip the ssh probe
KNOWN_SSH_USERS = {
  GITHUB => "git",
  "gitlab.com" => "git",
  "codeberg.org" => "git",
  "git.paulmiro.de" => "git",
}.freeze
SSH_USERS = %w[git forgejo gitea gogs gitlab].freeze
SSH_PROBE_COMMAND = "ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=5".freeze

def log(msg)
  $stderr.puts(msg)
end

def die(msg)
  log(msg)
  exit 1
end

def usage
  die(<<~USAGE)
    usage: repo clone <repo>

    examples:
      repo clone torvalds/linux
      repo clone torvalds linux
      repo clone gh/torvalds/linux
      repo clone https://github.com/torvalds/linux.git
      repo clone git.example.com my/project
  USAGE
end

# Returns [host, [path segments...]]
def parse_spec(args)
  spec = args.join("/").strip
  spec = spec.sub(%r{\A[a-z][a-z0-9+.-]*://}i, "")
  spec = spec.sub(%r{\A[^@/]+@}, "")
  # scp-like syntax: host:owner/repo
  spec = spec.sub(%r{\A([^/:]+):(?!\d)}, '\1/')

  segments = spec.split("/").reject(&:empty?)
  usage if segments.empty?

  host =
    if HOST_ALIASES.key?(segments.first.downcase)
      HOST_ALIASES[segments.shift.downcase]
    elsif segments.first.include?(".")
      segments.shift.downcase
    else
      GITHUB
    end

  segments[-1] = segments[-1].delete_suffix(".git") unless segments.empty?

  if segments.any? { |s| s == "." || s == ".." || s.empty? }
    die("Invalid repository path: #{segments.join('/')}")
  end
  if host == GITHUB && segments.length != 2
    die("GitHub repositories must be given as <owner>/<repo>, got: #{segments.join('/')}")
  end
  die("Please specify an owner and a repository") if segments.length < 2

  [host, segments]
end

def http_get_json(uri, limit = 5)
  die("Too many redirects while querying #{uri}") if limit.zero?
  res = Net::HTTP.get_response(uri, {
    "Accept" => "application/vnd.github+json",
    "User-Agent" => "repo-clone-script",
  })
  case res
  when Net::HTTPSuccess
    JSON.parse(res.body)
  when Net::HTTPRedirection
    http_get_json(URI(res["location"]), limit - 1)
  else
    [res.code, res.body]
  end
end

def github_full_name(owner, name)
  begin
    out, _, status = Open3.capture3("gh", "api", "repos/#{owner}/#{name}", "--jq", ".full_name")
    return out.strip if status.success? && !out.strip.empty?
  rescue Errno::ENOENT
    # gh not installed
  end

  begin
    result = http_get_json(URI("https://api.github.com/repos/#{owner}/#{name}"))
  rescue StandardError => e
    die("Could not query the GitHub API: #{e.message}")
  end

  return result.fetch("full_name") if result.is_a?(Hash)

  code, body = result
  message = (JSON.parse(body)["message"] rescue body)
  if code == "404"
    die("GitHub repository #{owner}/#{name} not found (if it is private, run `gh auth login`)")
  end
  die("GitHub API returned #{code}: #{message}")
end

# Walks ~/repos segment by segment, matching each directory name case-insensitively.
def find_existing(segments)
  segments.reduce(REPOS_ROOT) do |dir, seg|
    exact = File.join(dir, seg)
    next exact if File.directory?(exact)
    return nil unless File.directory?(dir)

    match = Dir.children(dir).find { |c| c.casecmp?(seg) && File.directory?(File.join(dir, c)) }
    return nil if match.nil?

    File.join(dir, match)
  end
end

def exit_if_exists(segments)
  existing = find_existing(segments)
  return if existing.nil?

  log("Path already taken, still cd'ing there...")
  puts(existing)
  exit 1
end

def port_open?(host, port)
  Socket.tcp(host, port, connect_timeout: 3) { true }
rescue StandardError
  false
end

def ssh_url_works?(url)
  env = { "GIT_SSH_COMMAND" => SSH_PROBE_COMMAND, "GIT_TERMINAL_PROMPT" => "0" }
  _, _, status = Open3.capture3(env, "git", "ls-remote", "--", url, "HEAD")
  status.success?
end

def clone_url(host, path)
  return "#{KNOWN_SSH_USERS[host]}@#{host}:#{path}.git" if KNOWN_SSH_USERS.key?(host)

  if port_open?(host, 22)
    SSH_USERS.each do |user|
      url = "#{user}@#{host}:#{path}.git"
      log("Trying #{url} ...")
      return url if ssh_url_works?(url)
    end
    log("No SSH user worked, falling back to https")
  else
    log("SSH port on #{host} is not reachable, falling back to https")
  end
  "https://#{host}/#{path}.git"
end

def remove_empty_parents(dir)
  while dir.start_with?("#{REPOS_ROOT}/") && File.directory?(dir) && Dir.empty?(dir)
    Dir.rmdir(dir)
    dir = File.dirname(dir)
  end
end

def clone(args)
  host, segments = parse_spec(args)

  exit_if_exists([host, *segments])

  if host == GITHUB
    segments = github_full_name(*segments).split("/")
    exit_if_exists([host, *segments])
  end

  path = segments.join("/")
  url = clone_url(host, path)
  target = File.join(REPOS_ROOT, host, *segments)
  parent = File.dirname(target)

  FileUtils.mkdir_p(parent)
  log("Cloning #{url} into #{target}")
  unless system("git", "clone", "--recursive", "--", url, target, out: :err)
    remove_empty_parents(parent)
    die("git clone failed")
  end

  puts(target)
end

command, *rest = ARGV
case command
when "clone"
  usage if rest.empty?
  clone(rest)
else
  log("Unknown command: #{command}") unless command.nil?
  usage
end
