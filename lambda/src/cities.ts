/** A place we collect weather for. One city per South African province. */
export interface City {
  /** URL- and S3-safe identifier, also used as the city column downstream. */
  slug: string;
  name: string;
  province: string;
  latitude: number;
  longitude: number;
}

export const CITIES: readonly City[] = [
  {
    slug: "johannesburg",
    name: "Johannesburg",
    province: "Gauteng",
    latitude: -26.2041,
    longitude: 28.0473,
  },
  {
    slug: "cape_town",
    name: "Cape Town",
    province: "Western Cape",
    latitude: -33.9249,
    longitude: 18.4241,
  },
  {
    slug: "durban",
    name: "Durban",
    province: "KwaZulu-Natal",
    latitude: -29.8587,
    longitude: 31.0218,
  },
  {
    slug: "gqeberha",
    name: "Gqeberha",
    province: "Eastern Cape",
    latitude: -33.9608,
    longitude: 25.6022,
  },
  {
    slug: "bloemfontein",
    name: "Bloemfontein",
    province: "Free State",
    latitude: -29.0852,
    longitude: 26.1596,
  },
  {
    slug: "polokwane",
    name: "Polokwane",
    province: "Limpopo",
    latitude: -23.9045,
    longitude: 29.4689,
  },
  {
    slug: "mbombela",
    name: "Mbombela",
    province: "Mpumalanga",
    latitude: -25.4658,
    longitude: 30.9853,
  },
  {
    slug: "upington",
    name: "Upington",
    province: "Northern Cape",
    latitude: -28.4478,
    longitude: 21.2561,
  },
  {
    slug: "mahikeng",
    name: "Mahikeng",
    province: "North West",
    latitude: -25.856,
    longitude: 25.6403,
  },
];
