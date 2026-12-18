using Amazon.Runtime;
using Amazon.S3;
using MyApp.Data;
using MyApp.Services;
using Microsoft.EntityFrameworkCore;

var builder = WebApplication.CreateBuilder(args);

// Add services to the container.

builder.Services.AddControllers();
// Learn more about configuring OpenAPI at https://aka.ms/aspnet/openapi
builder.Services.AddOpenApi();

// SQL Server on Amazon RDS. The connection string comes from configuration, e.g. the
// environment variable ConnectionStrings__DefaultConnection or user-secrets (never commit it).
var connectionString = builder.Configuration.GetConnectionString("DefaultConnection");
if (string.IsNullOrWhiteSpace(connectionString))
{
    throw new InvalidOperationException(
        "ConnectionStrings:DefaultConnection is not configured. Set it to the RDS SQL Server connection string.");
}

builder.Services.AddDbContext<ApplicationDbContext>(
    options => options.UseSqlServer(connectionString, sql => sql.EnableRetryOnFailure(5, TimeSpan.FromSeconds(10), null))
        );

builder.Services.AddSwaggerGen();

builder.Services.AddCors(
    options =>
    {
        options.AddPolicy("ReactApp", policy =>
        {
            policy.WithOrigins("http://localhost:5173", "http://fsdaoct242ruproductsitebucket.s3-website.eu-north-1.amazonaws.com")
                  .AllowAnyHeader()
                  .AllowAnyMethod();
        });
    }
    );

builder.Services.AddSingleton<IAmazonS3>(
    _ =>
    {
        var awsSection = builder.Configuration.GetSection("AWS");
        var settings = awsSection.Get<AWSSettings>();

        var region = Amazon.RegionEndpoint.GetBySystemName(settings!.Region);
        if (!string.IsNullOrWhiteSpace(settings.AccessKey) && !string.IsNullOrWhiteSpace(settings.SecretKey))
        {
            var credentials = new BasicAWSCredentials(settings.AccessKey, settings.SecretKey);
            return new AmazonS3Client(credentials, region);
        }
        return new AmazonS3Client(region);
    }

    );

builder.Services.AddScoped<IStorage, S3Service>();

var app = builder.Build();

// Configure the HTTP request pipeline.
if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
    app.UseSwagger();
    app.UseSwaggerUI();
}

app.UseCors("ReactApp");

app.UseHttpsRedirection();
app.UseStaticFiles();
app.UseRouting();

app.UseAuthorization();

app.MapControllers();

app.MapFallbackToFile("index.html");

using (var scope = app.Services.CreateScope())
{
    var dbContext = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
    // creates the database on a fresh RDS instance and applies pending migrations
    await dbContext.Database.MigrateAsync();
    await DbSeeder.SeedAsync(dbContext);
}

app.Run();
