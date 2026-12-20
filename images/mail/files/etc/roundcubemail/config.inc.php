<?php
// Roundcube, the webmail at https://mail.deverenozcan.com - from the LAN only
// (the home router forwards no 443; OPNsense lets only the LAN in). Over the
// package's defaults.inc.php; docs/decisions/0019.

// The data disk: the database (contacts, settings) survives a rebuilt VM.
$config['db_dsnw'] = 'sqlite:////var/mnt/mail/roundcube/roundcube.db?mode=0640';

// The mail server is this VM. Over TLS to itself, checked against the
// certificate's name.
$tls = ['ssl' => ['peer_name' => 'mail.deverenozcan.com', 'verify_peer' => true]];
$config['imap_host'] = 'ssl://127.0.0.1:993';
$config['imap_conn_options'] = $tls;
$config['smtp_host'] = 'ssl://127.0.0.1:465';
$config['smtp_conn_options'] = $tls;
$config['smtp_user'] = '%u';
$config['smtp_pass'] = '%p';

$config['username_domain'] = 'deverenozcan.com';
$config['mail_domain'] = 'deverenozcan.com';
$config['product_name'] = 'deverenozcan.com';
$config['language'] = 'tr_TR';
$config['skin'] = 'elastic';
$config['plugins'] = ['archive', 'zipdownload', 'markasjunk'];
$config['junk_mbox'] = 'Junk';

$config['force_https'] = true;
$config['use_https'] = true;
$config['session_lifetime'] = 60;
$config['login_rate_limit'] = 3;
$config['enable_installer'] = false;
$config['log_driver'] = 'syslog';
$config['temp_dir'] = '/var/lib/roundcubemail/temp';

// des_key: made once on the data disk by mail-setup, never in git.
include '/var/mnt/mail/roundcube/secret.inc.php';
