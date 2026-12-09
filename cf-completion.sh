#!/bin/bash
# Bash/Zsh completion script for cf (Cloudflare DNS Manager)
#
# Installation:
# Add to ~/.zshrc or ~/.bashrc:
#   source ~/sites/cf-manager/cf-completion.sh

# Function to get domains (used by both bash and zsh)
_cf_get_domains() {
    local cache_file="/tmp/.cf_domains_cache"
    local cache_time=300  # 5 minutes

    # Check if cache exists and is recent
    if [ -f "$cache_file" ] && [ $(($(date +%s) - $(stat -f %m "$cache_file" 2>/dev/null || stat -c %Y "$cache_file" 2>/dev/null))) -lt $cache_time ]; then
        cat "$cache_file"
    else
        # Fetch domains and cache them (filter out headers and formatting)
        php ~/sites/cf-manager/cli.php list 2>/dev/null | \
            grep -v "DOMAIN" | \
            grep -v "^$" | \
            grep -v "====" | \
            grep -v "Found" | \
            grep -v "Fetching" | \
            grep -v "Cloudflare" | \
            awk '{print $1}' | \
            grep '\.' > "$cache_file" 2>/dev/null
        cat "$cache_file"
    fi
}

# Zsh completion
if [ -n "$ZSH_VERSION" ]; then
    # Don't reinitialize compinit if already done (e.g., by Oh My Zsh)
    # Just ensure it's loaded
    if ! type compdef &>/dev/null; then
        autoload -Uz compinit
        compinit -i
    fi

    _cf_zsh() {
        local line state

        # Define tag order to prevent file completion
        zstyle ':completion:*:*:cf:*' tag-order '!files'

        _arguments -C -S \
            '1: :->first' \
            '2: :->second' \
            '*:: :->rest'

        case $state in
            first)
                local -a commands domains all_completions
                commands=(
                    'list:List all domains with NS status'
                    'info:Show detailed domain information'
                    'sub:Create/update one subdomain A record (never creates a zone)'
                )

                # Get domains
                local domain_list
                domain_list=$(_cf_get_domains)
                if [ -n "$domain_list" ]; then
                    while IFS= read -r domain; do
                        [ -n "$domain" ] && domains+=("$domain:Update domain DNS")
                    done <<< "$domain_list"
                fi

                all_completions=($commands $domains)
                _describe -V 'commands and domains' all_completions
                ;;

            second)
                case $words[2] in
                    info)
                        local -a domains
                        local domain_list
                        domain_list=$(_cf_get_domains)
                        if [ -n "$domain_list" ]; then
                            while IFS= read -r domain; do
                                [ -n "$domain" ] && domains+=("$domain")
                            done <<< "$domain_list"
                        fi
                        _describe -V 'domains' domains
                        ;;
                    list)
                        _message 'no more arguments'
                        ;;
                    sub)
                        _message 'subdomain (e.g. api.example.com)'
                        ;;
                    *)
                        _message 'IP address'
                        ;;
                esac
                ;;

            rest)
                # $line holds the positional args: for `sub`, the third one is the IP.
                if [[ $line[1] == "sub" && ${#line} -eq 3 ]]; then
                    _message 'IP address'
                elif [[ $line[1] != "info" && $line[1] != "list" ]]; then
                    local -a options
                    options=(
                        '--no-proxy:Disable Cloudflare proxy'
                        '--ttl=:Set TTL in seconds'
                    )
                    [[ $line[1] == "sub" ]] && options+=('--dry-run:Show what would change without changing it')
                    _describe -V 'options' options
                else
                    _message 'no more arguments'
                fi
                ;;
        esac
    }

    # Disable file completion for cf command
    zstyle ':completion:*:*:cf:*' file-patterns ''
    zstyle ':completion:*:*:cf:*' tag-order '!files !all-files'

    # Register completion
    compdef _cf_zsh cf

# Bash completion
else
    _cf_completion() {
        local cur prev commands
        COMPREPLY=()
        cur="${COMP_WORDS[COMP_CWORD]}"
        prev="${COMP_WORDS[COMP_CWORD-1]}"

        # Main commands
        commands="list info sub"

        # If we're completing the first argument
        if [ $COMP_CWORD -eq 1 ]; then
            # Get domains
            local domains=$(_cf_get_domains | tr '\n' ' ')

            # Combine commands and domains for completion
            COMPREPLY=( $(compgen -W "${commands} ${domains}" -- ${cur}) )
            return 0
        fi

        # If previous word is 'info', complete with domain names
        if [ "$prev" = "info" ]; then
            local domains=$(_cf_get_domains | tr '\n' ' ')
            COMPREPLY=( $(compgen -W "${domains}" -- ${cur}) )
            return 0
        fi

        # If we're on the third argument (after domain and IP), suggest options
        if [ $COMP_CWORD -eq 3 ] && [ "${COMP_WORDS[1]}" != "info" ] && [ "${COMP_WORDS[1]}" != "list" ]; then
            COMPREPLY=( $(compgen -W "--no-proxy --ttl= --dry-run" -- ${cur}) )
            return 0
        fi
    }

    # Register the completion function
    complete -F _cf_completion cf
fi
