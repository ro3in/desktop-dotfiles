if status is-interactive
    # Commands to run in interactive sessions can go here
end

fish_add_path /home/robin/.spicetify

fish_add_path ~/.local/bin


function claude --wraps=claude
    if not pgrep -f "router.js" >/dev/null
        nohup node "$HOME/.claude/router.js" >/tmp/claude-router.log 2>&1 &
        disown
        for i in (seq 1 20)
            nc -z 127.0.0.1 8787 2>/dev/null; and break
            sleep 0.05
        end
    end
    command claude $argv
end
