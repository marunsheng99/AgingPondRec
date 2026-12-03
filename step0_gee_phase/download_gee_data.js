
var table = ee.FeatureCollection("your_data")

var startDate = '1984-01-01';
var endDate = '2022-12-31';

function myNDWIdl(points) {
  var maskLandsatClouds = function (image) {
    var qa = image.select('QA_PIXEL');
    var cloudBitMask = 1 << 3;
    var cloudShadowBitMask = 1 << 4;
    var mask = qa.bitwiseAnd(cloudBitMask).eq(0)
      .and(qa.bitwiseAnd(cloudShadowBitMask).eq(0));
    return image.updateMask(mask)
      .copyProperties(image, ['system:time_start']);
  };


  var getINDEXs = function (image) {
    var bandlist = {
      'GREEN': image.select('GREEN'),
      'SWIR1': image.select('SWIR1'),
      'SWIR2': image.select('SWIR2'),
      'NIR': image.select('NIR'),
      'RED': image.select('RED')
    };

    var ndwi = image.normalizedDifference(['GREEN', 'NIR']).rename('NDWI');
    var mndwi = image.normalizedDifference(['GREEN', 'SWIR1']).rename('MNDWI');
    var awei = image.expression({
      expression: "4 * GREEN - 4 * SWIR1 - 0.25 * NIR + 2.75 * SWIR2",
      map: bandlist
    }).rename('AWEI');
    return image.addBands(ndwi).addBands(mndwi).addBands(awei);

  };

  var landsat8 = ee.ImageCollection('LANDSAT/LC08/C02/T1_L2')
    .filterBounds(points)
    .filterDate(startDate, endDate) 
    .map(maskLandsatClouds)
    .map(function (image) {
      return image.select(['SR_B3', 'SR_B4', 'SR_B5', 'SR_B6', 'SR_B7'], ['GREEN', 'RED', 'NIR', 'SWIR1', 'SWIR2'])
        .multiply(0.0000275).add(-0.2)
        .copyProperties(image, ['system:time_start']);
    })
    .map(getINDEXs);

  var landsat7 = ee.ImageCollection('LANDSAT/LE07/C02/T1_L2')
    .filterBounds(points)
    .filterDate(startDate, endDate)  
    .map(maskLandsatClouds)
    .map(function (image) {
      return image.select(['SR_B2', 'SR_B3', 'SR_B4', 'SR_B5', 'SR_B7'], ['GREEN', 'RED', 'NIR', 'SWIR1', 'SWIR2'])
        .multiply(0.0000275).add(-0.2)
        .copyProperties(image, ['system:time_start']);
    })
    .map(getINDEXs);

  var landsat5 = ee.ImageCollection('LANDSAT/LT05/C02/T1_L2')
    .filterBounds(points)
    .filterDate(startDate, endDate)    
    .map(maskLandsatClouds)
    .map(function (image) {
      return image.select(['SR_B2', 'SR_B3', 'SR_B4', 'SR_B5', 'SR_B7'], ['GREEN', 'RED', 'NIR', 'SWIR1', 'SWIR2'])
        .multiply(0.0000275).add(-0.2)
        .copyProperties(image, ['system:time_start']);
    })
    .map(getINDEXs);

  var csPlus = ee.ImageCollection('GOOGLE/CLOUD_SCORE_PLUS/V1/S2_HARMONIZED').select('cs_cdf');

  var sentinel2 = ee.ImageCollection('COPERNICUS/S2_SR_HARMONIZED')
    .filterBounds(points)
    .filterDate(startDate, endDate)    
    .linkCollection(csPlus,['cs_cdf'])
    .map(function (image) {
      var csMask = image.select('cs_cdf').gte(0.6);
      return image.select(['B3', 'B4', 'B8', 'B11', 'B12'], ['GREEN', 'RED', 'NIR', 'SWIR1', 'SWIR2'])
        .updateMask(csMask)
        .divide(10000) 
        .copyProperties(image, ['system:time_start']);
    })
    .map(getINDEXs);


  var landsatcollection = landsat5.merge(landsat7).merge(landsat8);
  var allCollection = landsatcollection.merge(sentinel2);
  
  print(allCollection.size());

  var extractAtPoints = function(image) {
    var date = image.date().format('YYYY-MM-dd');
    var unix = image.get('system:time_start');
    var samples = image.reduceRegions({
      collection: points,          
      reducer: ee.Reducer.first(), 
      scale: 30
    });
    return samples.map(function(f) {
      return f.set('date', date).set('unixdate', unix);
    });
  };

  var allFeatures = allCollection.map(extractAtPoints).flatten()
  allFeatures = allFeatures.filter(ee.Filter.notNull(['MNDWI']))
  .sort("unixdate").sort("Id");

  return allFeatures
}

var Results = myNDWIdl(table);

Export.table.toDrive({
  collection: Results,
  description: "name",
  fileFormat: 'CSV',
  folder: 'folder',
  selectors: ['date', 'unixdate', 'NDWI', 'MNDWI', 'AWEI', 'Id']
});