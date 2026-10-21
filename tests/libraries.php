<?php declare(strict_types = 1);

ini_set('display_errors', '1');
error_reporting(-1);

$imageFormats = ['avif', 'gif', 'jpg', 'png', 'webp'];

// test iconv
$value = iconv('UTF-8', 'ASCII//IGNORE//TRANSLIT', 'foo');

assert($value === 'foo');

// test bcmath extension
assert(bcadd('1', '2') === '3');

// test ds extension
$set = new DS\Set();
$set->add('foo');

assert($set->contains('foo') === true);

// ds 2.0 removed Ds\Hashable, which the projects built on the image implement
assert(interface_exists(Ds\Hashable::class) === true);

// test brotli extension
$compressed = brotli_compress('foo');
$uncompressed = brotli_uncompress($compressed);

assert($uncompressed === 'foo');

// test exif extension
foreach ($imageFormats as $format) {
	$type = exif_imagetype(__DIR__ . "/assets/image.$format");

	if ($format === 'jpg') {
		assert($type === IMAGETYPE_JPEG);
	} elseif ($format === 'png') {
		assert($type === IMAGETYPE_PNG);
	} elseif ($format === 'gif') {
		assert($type === IMAGETYPE_GIF);
	} elseif ($format === 'webp') {
		assert($type === IMAGETYPE_WEBP);
	} elseif ($format === 'avif') {
		assert($type === IMAGETYPE_AVIF);
	} else {
		throw new Exception("Unsupported image format: $format");
	}
}

// test gmp
$sum = gmp_add("123456789012345", "76543210987655");

assert(gmp_strval($sum) === "200000000000000");

// test igbinary
$igbinary = igbinary_serialize(['foo' => 'bar']);
$unigbinary = igbinary_unserialize($igbinary);

assert($unigbinary === ['foo' => 'bar']);

// test intl
$formatter = new NumberFormatter('en_US', NumberFormatter::CURRENCY);
$formatted = $formatter->formatCurrency(1234.56, 'USD');

assert($formatted === '$1,234.56');

$t = Transliterator::create('Any-Latin; Latin-ASCII');

assert($t->transliterate('你好世界') === 'ni hao shi jie');

// test gd
foreach ($imageFormats as $format) {
	$image = imagecreatefromstring(file_get_contents(__DIR__ . "/assets/image.$format"));
	assert($image !== false);

	$width = imagesx($image);
	$height = imagesy($image);
	$newImage = imagecreatetruecolor($width / 2, $height / 2);

	imagecopyresampled($newImage, $image, 0, 0, 0, 0, $width / 2, $height / 2, $width, $height);

	if ($format === 'jpg') {
		imagejpeg($newImage, __DIR__ . "/assets/output.$format");
	} elseif ($format === 'png') {
		imagepng($newImage, __DIR__ . "/assets/output.$format");
	} elseif ($format === 'gif') {
		imagegif($newImage, __DIR__ . "/assets/output.$format");
	} elseif ($format === 'webp') {
		imagewebp($newImage, __DIR__ . "/assets/output.$format");
	} elseif ($format === 'avif') {
		imageavif($newImage, __DIR__ . "/assets/output.$format");
	} else {
		throw new Exception("Unsupported image format: $format");
	}

	$type = exif_imagetype(__DIR__ . "/assets/output.$format");

	if ($format === 'jpg') {
		assert($type === IMAGETYPE_JPEG);
	} elseif ($format === 'png') {
		assert($type === IMAGETYPE_PNG);
	} elseif ($format === 'gif') {
		assert($type === IMAGETYPE_GIF);
	} elseif ($format === 'webp') {
		assert($type === IMAGETYPE_WEBP);
	} elseif ($format === 'avif') {
		assert($type === IMAGETYPE_AVIF);
	} else {
		throw new Exception("Unsupported image format: $format");
	}
}

// test imagick
$imagick = new Imagick(__DIR__ . '/assets/image.png');

assert($imagick->getImageWidth() > 0);
assert($imagick->getImageHeight() > 0);

$imagick->resizeImage(10, 10, Imagick::FILTER_LANCZOS, 1);

assert($imagick->getImageWidth() === 10);
assert($imagick->getImageHeight() === 10);

$imagickFormats = Imagick::queryFormats();

foreach (['GIF', 'JPEG', 'PNG', 'WEBP'] as $format) {
	assert(in_array($format, $imagickFormats, true), sprintf('Imagick does not support %s', $format));
}

$imagick->setImageFormat('webp');
$webp = new Imagick();
$webp->readImageBlob($imagick->getImageBlob());

assert($webp->getImageFormat() === 'WEBP');

// test redis serializers and compressions
assert(defined('Redis::SERIALIZER_IGBINARY') === true);
assert(defined('Redis::COMPRESSION_ZSTD') === true);
assert(defined('Redis::COMPRESSION_LZ4') === true);

// test pcntl
$fn = static fn () => true;

assert(pcntl_signal(SIGTERM, $fn) === true);
assert(pcntl_signal_get_handler(SIGTERM) === $fn);

// test zlib
$compressed = gzcompress('foo');
$uncompressed = gzuncompress($compressed);
assert($uncompressed === 'foo');

// test extension_loaded
$extensions = [
	'iconv',
	'bcmath',
	'ds',
	'brotli',
	'exif',
	'gmp',
	'igbinary',
	'imagick',
	'intl',
	'gd',
	'pcntl',
	'pdo_mysql',
	'redis',
	'sockets',
	'sodium',
	'xdebug',
	'zip',
	'zlib',
	'Zend OPcache',
];

foreach ($extensions as $extension) {
	assert(extension_loaded($extension) === true, "Extension $extension is not loaded");
}

// extensions built from their GitHub sources must report their real version, not a placeholder (Composer reads it)
foreach (['brotli', 'ds', 'igbinary', 'imagick', 'redis', 'xdebug'] as $extension) {
	$version = (string) phpversion($extension);

	assert(preg_match('~^\d+\.\d+\.\d+~', $version) === 1, sprintf('Extension %s reports version "%s"', $extension, $version));
}

// test opcache is enabled
assert(function_exists('opcache_get_status') === true);
$status = opcache_get_status();
assert(is_array($status), 'Opcache status is not an array');
assert($status['opcache_enabled'] === true, 'Opcache is not enabled');
