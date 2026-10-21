<?php declare(strict_types = 1);

// Runs after setup-production, where assert() is compiled out (zend.assertions = -1)

if (extension_loaded('xdebug')) {
	fwrite(STDERR, "Xdebug is loaded after setup-production\n");
	exit(1);
}

if (ini_get('zend.assertions') !== '-1') {
	fwrite(STDERR, "php.ini-production is not used after setup-production\n");
	exit(1);
}

if (ini_get('opcache.validate_timestamps') !== '0') {
	fwrite(STDERR, "opcache.validate_timestamps is not disabled\n");
	exit(1);
}
