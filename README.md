# Dreamhost Dynamic DNS Script

============================

## A Dynamic DNS updater for use with the Dreamhost API

---

This script updates a DNS A or AAAA record hosted by DreamHost to your current IP
address via the Dreamhost API.

You need a new API key from the [web panel][panel] with these permissions:

```
- dns:read
- dns:write
```

The updater reads the current record with `GET /v1/dns/{domain}`. It updates
an existing record with `PUT /v1/dns/{domain}`, or creates it with
`POST /v1/dns/{domain}` when no matching A/AAAA record exists. DreamHost
processes writes asynchronously; after acceptance, the script polls task
status every five seconds and waits up to ten minutes for completion. It exits
successfully only when DreamHost reports task status `success`.

This script depends on `bash`, `curl`, `jq`, `sed`, and `dig`.

## Usage

---

The script can be run using either command line options or a configuration file.
A sample configuration file is found below.

## SYNOPSIS

`dynamicdns.bash [-Sdvlh46][-k API Key] [-D Domain]
 [-r Record] [-i New IP Address] [-L Logging (true/false)]`

## DESCRIPTION

The `dynamicdns.bash` utility reads a configuration file or command-line options
to update DNS records for a Dreamhost account.  Options provided at the command
line override any options specified within the configuration file.

The options are as follows:

>__-S__ Save any options provided via the command line
> to the configuration file.  
>
>__-d__ Save any options provided via the command line to the configuration file
> and do not update DNS.  
>
>__-v__ Enable verbose mode.  
>
>__-l__ Enable list-only mode, showing only current value returned
> by the Dreamhost API.  
>
>__-h__ Help text
>
>__-4__ IPv4 only (Otherwise will try IPv4 and then fall back to IPv6)
>
>__-6__ IPv6 only mode.
>
>__-k__ \<*API Key*\>  
> Dreamhost API Key with the permissions dns-list\_records,
> dns-remove\_record, and dns-add\_record.
>
>__-r__ \<*Record*\>
> The DNS Record to be updated.  
>
>__-D__ \<*Domain*\>
> DNS zone to update, such as `example.com`. Set this explicitly for
> multi-label zones such as `example.co.uk`.
>
>__-i__ \<*IP Address*\>
> Specify the IPv4 Address to update the Record to.  
> If no address is specified, the utility will use __dig__ to
> obtain the current public IPv4 Address of your computer.  
>
>__-L__ \<*(true/false)*\>
> Enables system logging via the __logger__ command.
> The configuration file sets logging to *true* by default.

## RUNNING WITH CRON

You can easily add this to your crontab with an entry like

```
@hourly ~/bin/dreamhost-dynamic-dns/dynamicdns.bash
```

## TODO

---

- Allow disabling of error logging

[panel]: https://panel.dreamhost.com/?tree=api.dashboard
