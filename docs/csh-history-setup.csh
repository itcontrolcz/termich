if ($?prompt) then
    bindkey -c '^X^R' '/usr/bin/printf "\\033]777;termich-history;data;"; history -h 2000 | /usr/bin/tail -c 262144 | /usr/bin/od -An -v -tx1; /usr/bin/printf "\\007"'
    /usr/bin/printf '\033]777;termich-history;ready\007'
endif
