{ config, ... }:
let
  inherit (config.flake.lib) outfit;
in
{
  flake.modules.nixos.isep-site =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      port = 8484;
      rendered = "/var/lib/isep-render";
      renderVersion = builtins.substring 0 12 (
        builtins.hashString "sha256" (
          builtins.readFile ./render.py + builtins.readFile ../../scripts/claude/sketch.typ
        )
      );
      tunnel = "a15e0de7-30b0-49c6-b701-06d631842ddf";
      notes = "/home/neru/notes/isep";
      public = "/var/lib/isep-public";
      siteVersion =
        "v"
        + builtins.substring 0 12 (
          builtins.hashString "sha256" (
            lib.concatMapStrings (f: builtins.hashFile "sha256" (./site + "/${f}")) (
              builtins.attrNames (builtins.readDir ./site)
            )
          )
        );
      page = pkgs.writeTextDir "page.html" (
        builtins.replaceStrings
          [ "/.site/tree.js" "/.site/note.js" "/.site/review.js" "/.site/list.js" ]
          [
            "/.site/${siteVersion}/tree.js"
            "/.site/${siteVersion}/note.js"
            "/.site/${siteVersion}/review.js"
            "/.site/${siteVersion}/list.js"
          ]
          (builtins.readFile ./page.html)
      );
      npm =
        path: hash:
        pkgs.fetchurl {
          url = "https://registry.npmjs.org/${path}.tgz";
          inherit hash;
        };
      libs = pkgs.runCommand "isep-site-libs" { } ''
        get() { mkdir "$2" && tar xzf "$1" -C "$2" --strip-components=1; }
        get ${npm "markdown-it/-/markdown-it-14.1.0" "sha256-fE+rTU05/pggan+77UseNXjytwtradMJQT4z7sFA4Z8="} md
        get ${npm "markdown-it-footnote/-/markdown-it-footnote-4.0.0" "sha256-MZ4ceEt0pztHPnahu3JdN3DFouQJ39jDDFBPOicS4nI="} footnote
        get ${npm "markdown-it-task-lists/-/markdown-it-task-lists-2.1.1" "sha256-jp7VFSlvEdcWpkYMC9Nf+hYwA6Nzptj2XVPqn4rsZn4="} tasks
        get ${npm "markdown-it-texmath/-/markdown-it-texmath-1.0.0" "sha256-r8ofMoBH7NmhIe0xSCMrkRZsN0dmARyPhTcqeg0YwrM="} texmath
        get ${npm "katex/-/katex-0.16.22" "sha256-6eDRZ9sxdUgcutr/OOjZCxMPaj3bRRpH5DxXf9UR82U="} katex
        get ${npm "@highlightjs/cdn-assets/-/cdn-assets-11.11.1" "sha256-KKBr9uvMIhjG6EK9tPHINTUIqMraWehREPkYkvVyYZU="} hljs
        get ${npm "mermaid/-/mermaid-11.4.0" "sha256-JvfV1UmM2ImzL5ETSbN3LVF9mct8Ah9qnK3KDRnyDhI="} mermaid
        mkdir -p $out/katex $out/mermaid/chunks
        cp md/dist/markdown-it.min.js footnote/dist/markdown-it-footnote.min.js \
          tasks/dist/markdown-it-task-lists.min.js texmath/texmath.js hljs/highlight.min.js $out/
        cp -r katex/dist/katex.min.js katex/dist/katex.min.css katex/dist/fonts $out/katex/
        cp mermaid/dist/mermaid.esm.min.mjs $out/mermaid/
        cp -r mermaid/dist/chunks/mermaid.esm.min $out/mermaid/chunks/
      '';
      csp = "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob: https:; object-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'self'";
      fonts =
        pkgs.runCommand "isep-site-fonts"
          {
            nativeBuildInputs = [
              (pkgs.python3.withPackages (ps: [
                ps.fonttools
                ps.brotli
              ]))
            ];
          }
          ''
            shopt -s nullglob
            mkdir $out
            for f in ${
              lib.concatMapStringsSep " " (p: "${p}/share/fonts/*/NerdFonts/*/*NerdFontMono-{Regular,Bold}.*") (
                with pkgs.nerd-fonts;
                [
                  geist-mono
                  go-mono
                  jetbrains-mono
                ]
              )
            } ${outfit pkgs}/share/fonts/truetype/Outfit-{Regular,Bold}.ttf; do
              name=$(basename "$f")
              name=''${name%.*}
              pyftsubset "$f" --flavor=woff2 \
                --unicodes=U+0020-024F,U+2000-206F,U+20AC,U+2190-21FF,U+2200-22FF,U+2500-25FF \
                --output-file="$out/''${name/NerdFontMono/ Nerd Font Mono}.woff2"
            done
            pyftsubset ${pkgs.lucide}/share/fonts/truetype/Lucide.ttf --flavor=woff2 \
              --unicodes=U+E000-E6FF --output-file=$out/lucide.woff2
          '';
      routes = ''
        bind 127.0.0.1
        header X-Robots-Tag "noindex, nofollow"
        header X-Content-Type-Options nosniff
        root * /srv/isep

        @blocked path_regexp /(\.|node_modules(/|$))
        @climbing vars_regexp {http.request.uri.path} /\.\.(/|$)
        @file {
          not path *.md
          file
        }
        @sandboxed not path *.pdf
        @folder {
          not path */
          file {path}/
        }
        @index {
          path_regexp index ^(/[^/]+/.+/)index\.md$
          not query download=*
          file
        }
        @download {
          query download=*
          file
        }

        route {
          respond /robots.txt "User-agent: *
        Disallow: /"
          handle /.site/theme.css {
            root * /var/lib/isep-site
            rewrite * /theme.css
            header Cache-Control no-cache
            file_server
          }
          handle /.site/favicon.svg {
            root * /var/lib/isep-site
            rewrite * /favicon.svg
            header Cache-Control no-cache
            file_server
          }
          handle_path /.site/fonts/* {
            root * ${fonts}
            @found file
            header @found Access-Control-Allow-Origin *
            header @found Content-Type font/woff2
            header @found Cache-Control "public, max-age=604800"
            file_server
          }
          handle_path /.site/render/* {
            root * ${rendered}/${renderVersion}
            @found file
            header @found Cache-Control "public, max-age=31536000, immutable"
            file_server
          }
          handle_path /.site/lib/* {
            root * ${libs}
            @found file
            header @found Access-Control-Allow-Origin *
            header @found Cache-Control "public, max-age=604800"
            file_server
          }
          handle_path /.site/${siteVersion}/* {
            root * ${./site}
            header Cache-Control "public, max-age=31536000, immutable"
            file_server
          }
          handle_path /.site/* {
            root * ${./site}
            header Cache-Control no-cache
            file_server
          }
          respond @blocked 404
          respond @climbing 404
          redir @folder {path}/{http.request.uri.prefixed_query} 308
          redir @index {re.index.1} 308
          handle @download {
            header Content-Disposition attachment
            file_server
          }
          handle @file {
            header @sandboxed Content-Security-Policy "sandbox allow-scripts"
            file_server
          }
          handle {
            header Content-Security-Policy "${csp}"
            root * ${page}
            rewrite * /page.html
            templates {
              root /srv/isep
            }
            file_server
          }
        }
        handle_errors 404 {
          vars missing true
          header Content-Security-Policy "${csp}"
          root * ${page}
          rewrite * /page.html
          templates {
            root /srv/isep
          }
          file_server {
            status 404
          }
        }
      '';
    in
    {
      services.caddy = {
        enable = true;
        virtualHosts."http://:${toString port}".extraConfig = routes;
      };

      systemd.services.caddy.serviceConfig.BindReadOnlyPaths = [ "-${public}:/srv/isep" ];

      systemd.services.isep-publish = {
        description = "Mirror the published part of the ISEP notes, honouring .ignore files";
        wantedBy = [ "multi-user.target" ];
        before = [
          "caddy.service"
          "isep-render.service"
        ];
        environment = {
          NOTES = notes;
          PUBLIC = public;
        };
        path = [ pkgs.inotify-tools ];
        serviceConfig = {
          ExecStart = "${
            pkgs.python3.withPackages (ps: [ ps.pathspec ])
          }/bin/python3 ${../../scripts/isep-site/isep-publish.py}";
          User = "neru";
          Group = "users";
          Restart = "always";
          RestartSec = 2;
          ProtectSystem = "strict";
          ProtectHome = "read-only";
          ReadWritePaths = [ public ];
          PrivateTmp = true;
          PrivateNetwork = true;
          NoNewPrivileges = true;
        };
      };

      systemd.tmpfiles.rules = [
        "d /var/lib/isep-site 0755 neru users -"
        "d ${rendered} 0755 isep-render isep-render -"
        "d ${public} 0755 neru users -"
      ];

      users.users.isep-render = {
        isSystemUser = true;
        group = "isep-render";
      };
      users.groups.isep-render = { };

      systemd.services.isep-render = {
        description = "Render PlantUML, Graphviz, Typst and sketch blocks for isep.neru.sh";
        wantedBy = [ "multi-user.target" ];
        environment = {
          STATE_DIRECTORY = rendered;
          RENDER_VERSION = renderVersion;
          NOTES = "/srv/isep";
          THEME = "/var/lib/isep-site/theme.css";
          PLANTUML = lib.getExe pkgs.plantuml;
          DOT = "${pkgs.graphviz}/bin/dot";
          TYPST = lib.getExe pkgs.typst;
          SKETCH = ../../scripts/claude/sketch.typ;
          PLANTUML_SECURITY_PROFILE = "SANDBOX";
          JAVA_TOOL_OPTIONS = "-Djava.awt.headless=true -Xmx512m";
          HOME = "/tmp";
        };
        serviceConfig = {
          ExecStart = "${lib.getExe pkgs.python3} ${./render.py}";
          User = "isep-render";
          Group = "isep-render";
          Restart = "on-failure";
          ReadWritePaths = [ rendered ];
          BindReadOnlyPaths = [ "-${public}:/srv/isep" ];
          PrivateTmp = true;
          ProtectSystem = "strict";
          ProtectHome = "tmpfs";
          NoNewPrivileges = true;
          PrivateDevices = true;
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectControlGroups = true;
          PrivateNetwork = true;
          CapabilityBoundingSet = "";
          MemoryMax = "1G";
        };
      };

      sops.secrets.cloudflared-isep = { };

      services.cloudflared = {
        enable = true;
        tunnels.${tunnel} = {
          credentialsFile = config.sops.secrets.cloudflared-isep.path;
          ingress."isep.neru.sh" = "http://127.0.0.1:${toString port}";
          default = "http_status:404";
        };
      };

      systemd.services."cloudflared-tunnel-${tunnel}" = {
        startLimitIntervalSec = 0;
        serviceConfig.RestartSec = 5;
      };

      sops.secrets.cloudflare-isep-deploy = { };

      systemd.services.isep-site-mirror = {
        description = "Upload the offline copy of isep.neru.sh to Cloudflare";
        after = [
          "caddy.service"
          "network-online.target"
        ];
        wants = [ "network-online.target" ];
        environment = {
          NOTES = public;
          PORT = toString port;
          SITE = "${./site}";
          LIBS = "${libs}";
          FONTS = "${fonts}";
          THEME = "/var/lib/isep-site/theme.css";
          RENDERED = "${rendered}/${renderVersion}";
          CONFIG = pkgs.writeText "wrangler.json" (
            builtins.toJSON {
              name = "isep-site";
              main = "${./worker.js}";
              compatibility_date = "2026-09-01";
              workers_dev = false;
              routes = [
                {
                  pattern = "isep.neru.sh/*";
                  zone_name = "neru.sh";
                }
              ];
              assets = {
                directory = "./assets";
                binding = "ASSETS";
                run_worker_first = true;
                html_handling = "none";
                not_found_handling = "none";
              };
            }
          );
        };
        serviceConfig = {
          Type = "oneshot";
          User = "neru";
          CacheDirectory = "isep-site-mirror";
          LoadCredential = "token:${config.sops.secrets.cloudflare-isep-deploy.path}";
          ExecStart = lib.getExe (
            pkgs.writeShellApplication {
              name = "isep-site-mirror";
              runtimeInputs = with pkgs; [
                coreutils
                curl
                findutils
                jq
                rsync
                wrangler
              ];
              text = builtins.readFile ../../scripts/isep-site/isep-site-mirror.sh;
            }
          );
        };
      };

      systemd.timers.isep-site-mirror = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = "hourly";
          Persistent = true;
        };
      };
    };

  flake.modules.homeManager.isep-site = {
    theme-engine.apps.isep-site = {
      template = builtins.readFile ./theme.css.tmpl;
      target = "/var/lib/isep-site/theme.css";
    };
    theme-engine.apps.isep-favicon = {
      template = builtins.readFile ./favicon.svg.tmpl;
      target = "/var/lib/isep-site/favicon.svg";
    };
  };
}
