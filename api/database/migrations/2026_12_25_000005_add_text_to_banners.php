<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('banners', function (Blueprint $t) {
            $t->string('heading')->nullable()->after('title');
            $t->string('description', 500)->nullable()->after('heading');
        });
    }

    public function down(): void
    {
        Schema::table('banners', function (Blueprint $t) {
            $t->dropColumn(['heading', 'description']);
        });
    }
};
